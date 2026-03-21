package service

import (
	"context"

	"github.com/fms/fms-server/internal/model"
	"github.com/fms/fms-server/internal/repository"
	"github.com/fms/fms-server/internal/util"
)

type DeviceService struct {
	deviceRepo *repository.DeviceRepository
}

func NewDeviceService(deviceRepo *repository.DeviceRepository) *DeviceService {
	return &DeviceService{deviceRepo: deviceRepo}
}

func (s *DeviceService) GetAllDevices(ctx context.Context) ([]model.Device, error) {
	// Keep logging at service layer so repository stays transport-agnostic and
	// handlers receive consistent errors without duplicated log noise.
	devices, err := s.deviceRepo.FindAll(ctx)
	if err != nil {
		log := util.GetLogger()
		log.Error().Err(err).Msg("Failed to fetch devices")
		return nil, err
	}
	return devices, nil
}

func (s *DeviceService) GetDeviceByID(ctx context.Context, deviceID string) (*model.Device, error) {
	// Not-found semantics are preserved from repository so handlers can translate
	// to 404 without service-specific wrapping.
	device, err := s.deviceRepo.FindByID(ctx, deviceID)
	if err != nil {
		return nil, err
	}
	return device, nil
}

func (s *DeviceService) GetDeviceReadings(ctx context.Context, deviceID string, options repository.ReadingQueryOptions) ([]model.DeviceReading, error) {
	// Query options are passed through unchanged to preserve caller-controlled
	// pagination/filter semantics.
	readings, err := s.deviceRepo.GetReadings(ctx, deviceID, options)
	if err != nil {
		return nil, err
	}
	return readings, nil
}

func (s *DeviceService) GetDeviceLatestReading(ctx context.Context, deviceID string) (*model.DeviceReading, error) {
	reading, err := s.deviceRepo.GetLatestReading(ctx, deviceID)
	if err != nil {
		return nil, err
	}
	return reading, nil
}
