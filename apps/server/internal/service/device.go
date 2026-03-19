package service

import (
	"context"

	"github.com/fms/fms-server/internal/model"
	"github.com/fms/fms-server/internal/repository"
	"github.com/fms/fms-server/internal/util"
)

// DeviceService provides read-only access to IoT flood-monitoring devices and
// their sensor readings. Device mutations (creation, configuration) are handled
// via MQTT in mqtt.go.
type DeviceService struct {
	deviceRepo *repository.DeviceRepository
}

// NewDeviceService creates a new DeviceService backed by the given repository.
func NewDeviceService(deviceRepo *repository.DeviceRepository) *DeviceService {
	return &DeviceService{deviceRepo: deviceRepo}
}

// GetAllDevices returns every registered device.
func (s *DeviceService) GetAllDevices(ctx context.Context) ([]model.Device, error) {
	devices, err := s.deviceRepo.FindAll(ctx)
	if err != nil {
		log := util.GetLogger()
		log.Error().Err(err).Msg("Failed to fetch devices")
		return nil, err
	}
	return devices, nil
}

// GetDeviceByID returns a device by its internal UUID.
func (s *DeviceService) GetDeviceByID(ctx context.Context, deviceID string) (*model.Device, error) {
	device, err := s.deviceRepo.FindByID(ctx, deviceID)
	if err != nil {
		return nil, err
	}
	return device, nil
}

// GetDeviceReadings returns historical readings for a device, filtered by the
// supplied query options (time range, limit, sort order).
func (s *DeviceService) GetDeviceReadings(ctx context.Context, deviceID string, options repository.ReadingQueryOptions) ([]model.DeviceReading, error) {
	readings, err := s.deviceRepo.GetReadings(ctx, deviceID, options)
	if err != nil {
		return nil, err
	}
	return readings, nil
}

// GetDeviceLatestReading returns the most recent reading for a device.
func (s *DeviceService) GetDeviceLatestReading(ctx context.Context, deviceID string) (*model.DeviceReading, error) {
	reading, err := s.deviceRepo.GetLatestReading(ctx, deviceID)
	if err != nil {
		return nil, err
	}
	return reading, nil
}
