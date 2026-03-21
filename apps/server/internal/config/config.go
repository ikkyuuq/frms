package config

import (
	"fmt"
	"time"

	"github.com/fms/fms-server/internal/util"
	"github.com/joho/godotenv"
)

type Config struct {
	Server   ServerConfig
	Database DatabaseConfig
	MQTT     MQTTConfig
	Weather  WeatherConfig
	Mapbox   MapboxConfig
	Firebase FirebaseConfig
	SendGrid SendGridConfig
	App      AppConfig
}

type ServerConfig struct {
	Host            string
	Port            string
	ReadTimeout     time.Duration
	WriteTimeout    time.Duration
	IdleTimeout     time.Duration
	ShutdownTimeout time.Duration
}

type DatabaseConfig struct {
	URL             string
	MaxConns        int32
	MinConns        int32
	MaxConnLifetime time.Duration
	MaxConnIdleTime time.Duration
}

type WeatherConfig struct {
	APIKey   string
	BaseURL  string
	CacheTTL time.Duration
}

type MapboxConfig struct {
	AccessToken string
}

type FirebaseConfig struct {
	Credentials string
	ProjectID   string
	DatabaseURL string
}

type SendGridConfig struct {
	APIKey      string
	FromAddress string
	FromName    string
}

type MQTTConfig struct {
	Protocol  string
	BrokerURL string
	Port      string
	Username  string
	Password  string
	Topic     string
	CA        string
}

type AppConfig struct {
	Env     string
	Version string
}

func Load() (*Config, error) {
	// Load .env file if exists (development)
	// Missing file is acceptable in container/prod environments where config is
	// injected directly via process env.
	_ = godotenv.Load()

	cfg := &Config{
		Server: ServerConfig{
			Host:            util.GetEnv("SERVER_HOST", "0.0.0.0"),
			Port:            util.GetEnv("SERVER_PORT", "8080"),
			ReadTimeout:     util.GetDurationEnv("SERVER_READ_TIMEOUT", 30) * time.Second,
			WriteTimeout:    util.GetDurationEnv("SERVER_WRITE_TIMEOUT", 30) * time.Second,
			IdleTimeout:     util.GetDurationEnv("SERVER_IDLE_TIMEOUT", 120) * time.Second,
			ShutdownTimeout: util.GetDurationEnv("SERVER_SHUTDOWN_TIMEOUT", 30) * time.Second,
		},
		Database: DatabaseConfig{
			URL:             util.GetEnv("DATABASE_URL", ""),
			MaxConns:        util.GetIntEnv("DATABASE_MAX_CONNS", 25),
			MinConns:        util.GetIntEnv("DATABASE_MIN_CONNS", 5),
			MaxConnLifetime: util.GetDurationEnv("DATABASE_MAX_CONN_LIFETIME", 60) * time.Minute,
			MaxConnIdleTime: util.GetDurationEnv("DATABASE_MAX_CONN_IDLE_TIME", 10) * time.Minute,
		},
		Weather: WeatherConfig{
			APIKey:   util.GetEnv("OPENWEATHERMAP_API_KEY", ""),
			CacheTTL: util.GetDurationEnv("WEATHER_CACHE_TTL", 5) * time.Minute,
		},
		Mapbox: MapboxConfig{
			AccessToken: util.GetEnv("MAPBOX_ACCESS_TOKEN", ""),
		},
		Firebase: FirebaseConfig{
			Credentials: util.GetEnv("FCM_CREDENTIALS_JSON", ""),
			ProjectID:   util.GetEnv("FCM_PROJECT_ID", ""),
			DatabaseURL: util.GetEnv("FIREBASE_DATABASE_URL", ""),
		},
		SendGrid: SendGridConfig{
			APIKey:      util.GetEnv("SENDGRID_API_KEY", ""),
			FromAddress: util.GetEnv("EMAIL_FROM_ADDRESS", ""),
			FromName:    util.GetEnv("EMAIL_FROM_NAME", "FRMS Alert System"),
		},
		MQTT: MQTTConfig{
			Protocol:  util.GetEnv("MQTT_PROTOCOL", "ssl"),
			BrokerURL: util.GetEnv("MQTT_BROKER_URL", "localhost"),
			Port:      util.GetEnv("MQTT_PORT", "8883"),
			Username:  util.GetEnv("MQTT_USERNAME", ""),
			Password:  util.GetEnv("MQTT_PASSWORD", ""),
			Topic:     util.GetEnv("MQTT_TOPIC", "device/+/+"),
			CA:        util.GetEnv("MQTT_CA_CONTENT", ""),
		},
		App: AppConfig{
			Env:     util.GetEnv("APP_ENV", "development"),
			Version: util.GetEnv("APP_VERSION", "1.0.0"),
		},
	}

	if err := cfg.Validate(); err != nil {
		return nil, err
	}

	return cfg, nil
}

func (c *Config) Validate() error {
	// Validation intentionally focuses on hard requirements; optional tuning values
	// rely on defaults so new environments can bootstrap with minimal config.
	if c.Database.URL == "" {
		return fmt.Errorf("DATABASE_URL is required")
	}
	if c.Firebase.Credentials == "" {
		return fmt.Errorf("FCM_CREDENTIALS_JSON is required")
	}
	if c.Firebase.ProjectID == "" {
		return fmt.Errorf("FCM_PROJECT_ID is required")
	}
	if c.Firebase.DatabaseURL == "" {
		return fmt.Errorf("FIREBASE_DATABASE_URL is required")
	}
	if c.Weather.APIKey == "" {
		return fmt.Errorf("OPENWEATHERMAP_API_KEY is required")
	}
	if c.SendGrid.APIKey == "" {
		return fmt.Errorf("SENDGRID_API_KEY is required")
	}
	if c.SendGrid.FromAddress == "" {
		return fmt.Errorf("EMAIL_FROM_ADDRESS is required")
	}
	if c.MQTT.BrokerURL == "" {
		return fmt.Errorf("MQTT_BROKER_URL is required")
	}
	return nil
}
