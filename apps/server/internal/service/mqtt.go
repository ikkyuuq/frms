package service

import (
	"context"
	"encoding/base64"
	"encoding/json"
	"fmt"
	"math/rand"
	"strings"
	"time"

	mqtt "github.com/eclipse/paho.mqtt.golang"
	"github.com/fms/fms-server/internal/client"
	"github.com/fms/fms-server/internal/config"
	"github.com/fms/fms-server/internal/model"
	"github.com/fms/fms-server/internal/repository"
	"github.com/fms/fms-server/internal/util"
)

// MQTTService connects to an MQTT broker (EMQX) and subscribes to device
// topics. It processes two message types:
//
//   - telemetry: sensor readings that are persisted, evaluated for alerts,
//     and synced to Firebase Realtime Database.
//   - configure: device registration/configuration updates that create or
//     update device records and sync config to RTDB.
//
// The service handles TLS, auto-reconnection, and graceful shutdown.
type MQTTService struct {
	client       mqtt.Client
	deviceRepo   *repository.DeviceRepository
	alertService *AlertService
	config       *config.MQTTConfig
	dbClient     *client.DatabaseClient
}

// decodeCACert attempts to decode a base64-encoded CA certificate. Returns the
// original byte slice unchanged if it already looks like PEM or decoding fails.
func decodeCACert(ca string) []byte {
	if ca == "" {
		return nil
	}
	// Check if it looks like base64 (single line, no PEM headers visible)
	if !strings.Contains(ca, "BEGIN CERTIFICATE") {
		decoded, err := base64.StdEncoding.DecodeString(ca)
		if err == nil {
			return decoded
		}
	}
	return []byte(ca)
}

// NewMQTTService creates a new MQTTService wired with the given repositories,
// alert service, and MQTT configuration.
func NewMQTTService(deviceRepo *repository.DeviceRepository, alertService *AlertService, cfg *config.MQTTConfig, dbClient *client.DatabaseClient) *MQTTService {
	return &MQTTService{
		deviceRepo:   deviceRepo,
		alertService: alertService,
		config:       cfg,
		dbClient:     dbClient,
	}
}

// Start connects to the configured MQTT broker, subscribes to the device topic
// pattern, and begins processing messages. A background goroutine listens for
// context cancellation to trigger graceful shutdown.
func (s *MQTTService) Start(ctx context.Context) error {
	log := util.GetLogger()
	connectAddress := fmt.Sprintf("%s://%s:%s", s.config.Protocol, s.config.BrokerURL, s.config.Port)
	seed := rand.NewSource(time.Now().Unix())
	clientID := fmt.Sprintf("server-mqtt-client-%d", seed.Int63())

	// Set up MQTT client options
	opts := mqtt.NewClientOptions()
	opts.AddBroker(connectAddress)
	opts.SetClientID(clientID)
	opts.SetUsername(s.config.Username)
	opts.SetPassword(s.config.Password)
	ca := decodeCACert(s.config.CA)
	if ca != nil {
		log.Info().Msg("Loading TLS configuration with custom CA")
	} else {
		log.Info().Msg("Loading TLS configuration with system CA pool")
	}
	opts.SetTLSConfig(util.LoadTLSConfig(ca))

	log.Debug().
		Str("broker", s.config.BrokerURL).
		Str("client_id", clientID).
		Msg("Configuring MQTT client")

	// Set connection callbacks
	opts.SetConnectionLostHandler(func(client mqtt.Client, err error) {
		log.Error().Err(err).Msg("MQTT connection lost")
	})

	opts.SetOnConnectHandler(func(client mqtt.Client) {
		log.Info().Msg("Connected to MQTT broker")

		// Subscribe to topic after connection
		// Subscribe to all sensor subtopics (telemetry and configure)
		// We expect topics like "sensors/{device_id}/telemetry" and "sensors/{device_id}/configure"
		topic := "device/+/+"
		if s.config.Topic != "" {
			topic = s.config.Topic
		}

		token := client.Subscribe(topic, 1, s.messageHandler)
		if token.Wait() && token.Error() != nil {
			log.Error().
				Err(token.Error()).
				Str("topic", topic).
				Msg("Failed to subscribe to MQTT topic")
		} else {
			log.Info().
				Str("topic", topic).
				Msg("Subscribed to MQTT topic")
		}
	})

	opts.SetReconnectingHandler(func(client mqtt.Client, opts *mqtt.ClientOptions) {
		log.Warn().Msg("Reconnecting to MQTT broker")
	})

	opts.SetAutoReconnect(true)
	opts.SetMaxReconnectInterval(10 * time.Second)

	s.client = mqtt.NewClient(opts)
	token := s.client.Connect()

	if token.Wait() && token.Error() != nil {
		log.Error().Err(token.Error()).Msg("Failed to connect to MQTT broker")
		return fmt.Errorf("failed to connect to MQTT broker: %w", token.Error())
	}

	log.Info().
		Str("broker", s.config.BrokerURL).
		Str("client_id", clientID).
		Msg("MQTT service started successfully")

	// Handle context cancellation
	go func() {
		<-ctx.Done()
		log.Info().Msg("Context cancelled, shutting down MQTT service")
		s.Stop()
	}()

	return nil
}

// messageHandler is the paho callback invoked for every incoming MQTT message.
// It routes messages to ProcessTelemetry or ProcessConfigure based on topic suffix.
func (s *MQTTService) messageHandler(client mqtt.Client, msg mqtt.Message) {
	log := util.GetLogger()

	log.Debug().
		Str("topic", msg.Topic()).
		Str("payload", string(msg.Payload())).
		Msg("Received MQTT message")

	// Router logic based on topic suffix
	topic := msg.Topic()
	var err error

	if strings.HasSuffix(topic, "/telemetry") {
		err = s.ProcessTelemetry(topic, msg.Payload())
	} else if strings.HasSuffix(topic, "/configure") {
		err = s.ProcessConfigure(topic, msg.Payload())
	} else {
		log.Warn().Str("topic", topic).Msg("Unknown topic suffix, ignoring message")
		return
	}

	if err != nil {
		log.Error().
			Err(err).
			Str("topic", msg.Topic()).
			Msg("Failed to process MQTT message")
	}
}

// ProcessTelemetry parses a telemetry payload, persists it as a device reading,
// triggers alert monitoring, and syncs the latest data to Firebase RTDB.
func (s *MQTTService) ProcessTelemetry(topic string, payload []byte) error {
	log := util.GetLogger()

	// Parse telemetry payload
	var telemetry model.TelemetryPayload
	if err := json.Unmarshal(payload, &telemetry); err != nil {
		return fmt.Errorf("failed to parse payload: %w", err)
	}

	// Validate device_id
	if telemetry.DeviceID == "" {
		return fmt.Errorf("missing id in payload")
	}

	log.Trace().
		Str("id", telemetry.DeviceID).
		Msg("Processing telemetry for device")

	// Create context with timeout for DB operations
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	device, err := s.deviceRepo.FindByDeviceID(ctx, telemetry.DeviceID)
	if err != nil {
		return fmt.Errorf("device %s not found: %w", telemetry.DeviceID, err)
	}

	// Parse timestamp or use current time
	var timestamp time.Time
	if telemetry.Timestamp != nil {
		timestamp = *telemetry.Timestamp
		if timestamp.IsZero() {
			timestamp = time.Now()
		}
	} else {
		timestamp = time.Now()
		telemetry.Timestamp = &timestamp
	}

	if telemetry.WaterSurfaceDistance == nil {
		return fmt.Errorf("missing water_surface_distance in payload")
	}
	distance := *telemetry.WaterSurfaceDistance

	if telemetry.Severity == "" {
		telemetry.Severity = util.CreateSeverity(distance, device.Threshold)
	}

	if telemetry.AirQuality != nil && !telemetry.AirQuality.IsValid() {
		return fmt.Errorf("invalid air_quality: %q", *telemetry.AirQuality)
	}

	// Create device reading
	reading := &model.DeviceReading{
		DeviceID:             telemetry.DeviceID,
		Timestamp:            timestamp,
		TemperatureBME:       telemetry.TemperatureBME,
		HumidityBME:          telemetry.HumidityBME,
		TemperatureDHT:       telemetry.TemperatureDHT,
		HumidityDHT:          telemetry.HumidityDHT,
		AirQuality:           telemetry.AirQuality,
		Pressure:             telemetry.Pressure,
		WaterSurfaceDistance: distance,
		RainDetected:         telemetry.RainDetected,
		RawData:              map[string]any{},
	}

	// Store reading in database
	if err := s.deviceRepo.NewReading(ctx, reading); err != nil {
		return fmt.Errorf("failed to store reading: %w", err)
	}

	// Trigger alert monitoring
	s.alertService.MonitorReadings(ctx, reading, device)

	// Sync to Firebase RTDB
	if s.dbClient != nil {
		path := fmt.Sprintf("devices/%s/latest", telemetry.DeviceID)
		if err := s.dbClient.Set(ctx, path, telemetry); err != nil {
			log.Error().Err(err).Str("id", telemetry.DeviceID).Msg("Failed to sync to Firebase RTDB")
		} else {
			log.Debug().Str("id", telemetry.DeviceID).Msg("Synced to Firebase RTDB")
		}
	}

	// Build log event with all sensor data
	logEvent := log.Info().
		Str("id", telemetry.DeviceID).
		Str("device_uuid", device.ID).
		Time("timestamp", timestamp)

	logEvent = logEvent.
		Float64("temperature(BME)", telemetry.TemperatureBME).
		Float64("humidity(BME)", telemetry.HumidityBME).
		Float64("temperature(DHT)", telemetry.TemperatureDHT).
		Float64("humidity(DHT)", telemetry.HumidityDHT).
		Float64("pressure", telemetry.Pressure).
		Float64("water_surface_distance", distance).
		Bool("rain_detected", telemetry.RainDetected)

	if telemetry.AirQuality != nil {
		logEvent = logEvent.Str("air_quality", string(*telemetry.AirQuality))
	}

	logEvent.Msg("Stored device reading")

	return nil
}

// ProcessConfigure handles device registration and configuration updates. New
// devices are created with defaults; existing devices have their status, location,
// metadata, and threshold merged. Changes are synced to Firebase RTDB.
func (s *MQTTService) ProcessConfigure(topic string, payload []byte) error {
	log := util.GetLogger()

	var configurePayload model.ConfigurePayload
	if err := json.Unmarshal(payload, &configurePayload); err != nil {
		return fmt.Errorf("failed to parse configure payload: %w", err)
	}

	if configurePayload.DeviceID == "" {
		return fmt.Errorf("missing id in payload")
	}

	// Create context with timeout
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	log.Info().Str("id", configurePayload.DeviceID).Msg("Processing device status/registration")

	// Check if device exists
	device, err := s.deviceRepo.FindByDeviceID(ctx, configurePayload.DeviceID)
	if err != nil {
		// Assume "no rows" error means device doesn't exist.
		// Default values for new device
		newDevice := &model.Device{
			DeviceID:  configurePayload.DeviceID,
			Status:    model.DeviceStatusActive,
			Location:  model.Location{Latitude: 0, Longitude: 0},
			Threshold: model.Threshold{Danger: 0, Info: 0, Safe: 0},
			Metadata:  model.Metadata{NotifyRadius: 0.0, RainDetectionEnabled: false},
		}

		if configurePayload.Status != "" {
			newDevice.Status = model.DeviceStatus(configurePayload.Status)
		}
		if configurePayload.Location != nil {
			newDevice.Location = *configurePayload.Location
		}
		if configurePayload.Metadata != nil {
			newDevice.Metadata = *configurePayload.Metadata
		}
		if configurePayload.Threshold != nil {
			newDevice.Threshold = *configurePayload.Threshold
		}

		if err := s.deviceRepo.Create(ctx, newDevice); err != nil {
			return fmt.Errorf("failed to register new device: %w", err)
		}
		log.Info().Str("id", configurePayload.DeviceID).Msg("Registered new device via MQTT configure")
		// Also sync to Firebase RTDB (info node)
		if s.dbClient != nil {
			path := fmt.Sprintf("devices/%s/info", configurePayload.DeviceID)
			if err := s.dbClient.Set(ctx, path, newDevice); err != nil {
				log.Error().Err(err).Msg("Failed to sync new device info to RTDB")
			}
		}
	} else {
		// Device exists - merge incoming fields with existing values
		status := device.Status
		if configurePayload.Status != "" {
			status = configurePayload.Status
		}
		location := device.Location
		if configurePayload.Location != nil {
			location = *configurePayload.Location
		}
		metadata := device.Metadata
		if configurePayload.Metadata != nil {
			metadata = *configurePayload.Metadata
		}
		threshold := device.Threshold
		if configurePayload.Threshold != nil {
			threshold = *configurePayload.Threshold
		}

		payload := &model.ConfigurePayload{
			DeviceID:  device.DeviceID,
			Status:    status,
			Location:  &location,
			Metadata:  &metadata,
			Threshold: &threshold,
		}

		if err := s.deviceRepo.UpdateDevice(ctx, device.ID, payload); err != nil {
			log.Error().Err(err).Str("id", configurePayload.DeviceID).Msg("Failed to update device")
			return err
		}

		log.Info().Str("id", configurePayload.DeviceID).Msg("Device updated via MQTT configure")

		// Sync updated info to Firebase RTDB
		if s.dbClient != nil {
			path := fmt.Sprintf("devices/%s/info", configurePayload.DeviceID)
			updatedInfo := map[string]interface{}{
				"status":    status,
				"location":  location,
				"metadata":  metadata,
				"threshold": threshold,
				"device_id": device.DeviceID,
				"id":        device.ID,
			}
			if err := s.dbClient.Set(ctx, path, updatedInfo); err != nil {
				log.Error().Err(err).Msg("Failed to sync updated device info to RTDB")
			}
		}
	}

	return nil
}

// Stop gracefully disconnects from the MQTT broker with a 2-second timeout.
func (s *MQTTService) Stop() error {
	log := util.GetLogger()

	if s.client != nil && s.client.IsConnected() {
		s.client.Disconnect(2000) // 2s timeout for graceful disconnect
		log.Info().Msg("MQTT service stopped")
	}
	return nil
}

// Publish sends a QoS-1 message to the given topic. Primarily useful for
// testing or injecting synthetic device responses.
func (s *MQTTService) Publish(topic string, payload []byte) error {
	log := util.GetLogger()

	if s.client == nil || !s.client.IsConnected() {
		return fmt.Errorf("MQTT client not connected")
	}

	token := s.client.Publish(topic, 1, false, payload)
	if token.Wait() && token.Error() != nil {
		log.Error().
			Err(token.Error()).
			Str("topic", topic).
			Msg("Failed to publish MQTT message")
		return fmt.Errorf("failed to publish: %w", token.Error())
	}

	log.Debug().
		Str("topic", topic).
		Str("payload", string(payload)).
		Msg("Published MQTT message")
	return nil
}

// IsConnected reports whether the MQTT client is currently connected to the broker.
func (s *MQTTService) IsConnected() bool {
	return s.client != nil && s.client.IsConnected()
}
