package service_test

import (
	"fmt"
	"testing"
	"time"

	"github.com/fms/fms-server/internal/model"
)

func TestAlertWorkflow(t *testing.T) {
	db, cleanup := setupTestDB(t)
	defer cleanup()

	// Initialize the test engine
	engine := NewTestEngine(t, db)

	t.Run("Alert Workflow: Escalate, Cooldown, and Auto-Resolve", func(t *testing.T) {
		ctx := engine.ctx

		uniqueDeviceStr := fmt.Sprintf("TEST-DEV-ALERT-%d", time.Now().UnixNano())
		// Unique device IDs keep runs isolated when tests share a real integration DB.

		// 1. Setup a test device directly in the DB
		var deviceID string
		err := engine.db.QueryRow(ctx, `
			INSERT INTO devices (device_id, location, status, threshold, metadata)
			VALUES ($1, ST_SetSRID(ST_MakePoint($2, $3), 4326), $4, $5, $6)
			RETURNING id
		`, uniqueDeviceStr, 100.0, 10.0, "active", `{"danger": 1.5, "info": 3.0, "safe": 4.0}`, `{"notify_radius": 5.0, "rain_detection_enabled": true}`).Scan(&deviceID)
		if err != nil {
			t.Fatalf("Failed to insert device: %v", err)
		}

		device := &model.Device{
			ID:       deviceID,
			DeviceID: uniqueDeviceStr,
			Threshold: model.Threshold{
				Danger: 1.5,
				Info:   3.0,
				Safe:   4.0,
			},
			Metadata: model.Metadata{
				NotifyRadius:         5.0,
				RainDetectionEnabled: true,
			},
			Location: model.Location{Latitude: 10.0, Longitude: 100.0},
		}

		// 2. Trigger reading inside alert zone (Should create initial alert)
		reading1 := &model.DeviceReading{
			WaterSurfaceDistance: 3.5, // < 4.0 safe threshold => info
			RainDetected:         false,
		}
		engine.AlertSvc.MonitorReadings(ctx, reading1, device)

		alerts, err := engine.AlertSvc.FindAlertsRecent(ctx, 50)
		if err != nil {
			t.Fatalf("Failed to fetch alerts: %v", err)
		}

		var firstAlert *model.Alert
		for _, a := range alerts {
			if a.Source == deviceID && a.Status == model.AlertStatusActive && a.Event == model.AlertEventFlood {
				alertCopy := a
				firstAlert = &alertCopy
				break
			}
		}
		if firstAlert == nil {
			t.Fatal("Expected active flood alert to be created, none found")
		}

		// 3. Trigger same reading immediately -> Should hit cooldown and NOT create a new alert
		engine.AlertSvc.MonitorReadings(ctx, reading1, device)

		alerts, _ = engine.AlertSvc.FindAlertsRecent(ctx, 50)
		var activeAlertAfterCooldown *model.Alert
		for _, a := range alerts {
			if a.Source == deviceID && a.Status == model.AlertStatusActive && a.Event == model.AlertEventFlood {
				alertCopy := a
				activeAlertAfterCooldown = &alertCopy
				break
			}
		}
		if activeAlertAfterCooldown == nil || activeAlertAfterCooldown.ID != firstAlert.ID {
			t.Fatalf("Expected same alert ID due to cooldown, got a different one or none")
		}

		// 4. Trigger much smaller distance -> Should ESCALATE (Resolve old, create new)
		reading2 := &model.DeviceReading{
			WaterSurfaceDistance: 1.0, // < 1.5 danger threshold => critical
			RainDetected:         false,
		}
		engine.AlertSvc.MonitorReadings(ctx, reading2, device)

		alerts, _ = engine.AlertSvc.FindAlertsRecent(ctx, 50)
		var escalatedAlert *model.Alert
		for _, a := range alerts {
			if a.Source == deviceID && a.Status == model.AlertStatusActive && a.Event == model.AlertEventFlood {
				alertCopy := a
				escalatedAlert = &alertCopy
				break
			}
		}
		if escalatedAlert == nil {
			t.Fatal("Expected new escalated alert, none found")
		}
		if escalatedAlert.ID == firstAlert.ID {
			t.Fatal("Expected new alert ID for escalation, but got the same ID")
		}
		if escalatedAlert.Severity != model.AlertSeverityCritical {
			t.Fatalf("Expected escalated alert severity to be critical, got %s", escalatedAlert.Severity)
		}

		// Verify old alert was automatically resolved
		oldAlert, _ := engine.AlertSvc.FindAlertByID(ctx, firstAlert.ID)
		if oldAlert.Status != model.AlertStatusResolved {
			t.Errorf("Expected old alert to be resolved after escalation, got %s", oldAlert.Status)
		}

		// 5. Trigger safe distance -> Should AUTO-RESOLVE active alert
		reading3 := &model.DeviceReading{
			WaterSurfaceDistance: 4.5, // >= 4.0 safe threshold
			RainDetected:         false,
		}
		engine.AlertSvc.MonitorReadings(ctx, reading3, device)

		finalAlert, _ := engine.AlertSvc.FindAlertByID(ctx, escalatedAlert.ID)
		if finalAlert.Status != model.AlertStatusResolved {
			t.Errorf("Expected active alert to be auto-resolved when distance returns to safe threshold, got %s", finalAlert.Status)
		}
	})

	t.Run("Resolved lower severity does not block immediate higher severity", func(t *testing.T) {
		ctx := engine.ctx

		uniqueDeviceStr := fmt.Sprintf("TEST-DEV-ALERT-RESOLVED-%d", time.Now().UnixNano())
		// Unique device IDs keep runs isolated when tests share a real integration DB.

		var deviceID string
		err := engine.db.QueryRow(ctx, `
			INSERT INTO devices (device_id, location, status, threshold, metadata)
			VALUES ($1, ST_SetSRID(ST_MakePoint($2, $3), 4326), $4, $5, $6)
			RETURNING id
		`, uniqueDeviceStr, 100.0, 10.0, "active", `{"danger": 1.5, "info": 3.0, "safe": 4.0}`, `{"notify_radius": 5.0, "rain_detection_enabled": true}`).Scan(&deviceID)
		if err != nil {
			t.Fatalf("Failed to insert device: %v", err)
		}

		device := &model.Device{
			ID:       deviceID,
			DeviceID: uniqueDeviceStr,
			Threshold: model.Threshold{
				Danger: 1.5,
				Info:   3.0,
				Safe:   4.0,
			},
			Metadata: model.Metadata{
				NotifyRadius:         5.0,
				RainDetectionEnabled: true,
			},
			Location: model.Location{Latitude: 10.0, Longitude: 100.0},
		}

		readingInfo := &model.DeviceReading{
			WaterSurfaceDistance: 3.5,
			RainDetected:         false,
		}
		engine.AlertSvc.MonitorReadings(ctx, readingInfo, device)

		alerts, err := engine.AlertSvc.FindAlertsRecent(ctx, 50)
		if err != nil {
			t.Fatalf("Failed to fetch alerts: %v", err)
		}

		var infoAlert *model.Alert
		for _, a := range alerts {
			if a.Source == deviceID && a.Status == model.AlertStatusActive && a.Event == model.AlertEventFlood {
				alertCopy := a
				infoAlert = &alertCopy
				break
			}
		}
		if infoAlert == nil {
			t.Fatal("Expected initial info alert to be created, none found")
		}

		readingSafe := &model.DeviceReading{
			WaterSurfaceDistance: 4.5,
			RainDetected:         false,
		}
		engine.AlertSvc.MonitorReadings(ctx, readingSafe, device)

		resolvedInfoAlert, _ := engine.AlertSvc.FindAlertByID(ctx, infoAlert.ID)
		if resolvedInfoAlert.Status != model.AlertStatusResolved {
			t.Fatalf("Expected info alert to be resolved after safe reading, got %s", resolvedInfoAlert.Status)
		}

		readingDanger := &model.DeviceReading{
			WaterSurfaceDistance: 2.0,
			RainDetected:         false,
		}
		engine.AlertSvc.MonitorReadings(ctx, readingDanger, device)

		alerts, _ = engine.AlertSvc.FindAlertsRecent(ctx, 50)
		var dangerAlert *model.Alert
		for _, a := range alerts {
			if a.Source == deviceID && a.Status == model.AlertStatusActive && a.Event == model.AlertEventFlood {
				alertCopy := a
				dangerAlert = &alertCopy
				break
			}
		}
		if dangerAlert == nil {
			t.Fatal("Expected danger alert to be created immediately after resolved info alert")
		}
		if dangerAlert.ID == infoAlert.ID {
			t.Fatal("Expected a new alert ID for higher severity after resolved alert")
		}
		if dangerAlert.Severity != model.AlertSeverityDanger {
			t.Fatalf("Expected escalated alert severity to be danger, got %s", dangerAlert.Severity)
		}

		engine.AlertSvc.MonitorReadings(ctx, readingDanger, device)

		alerts, _ = engine.AlertSvc.FindAlertsRecent(ctx, 50)
		var activeAfterSecondDanger *model.Alert
		for _, a := range alerts {
			if a.Source == deviceID && a.Status == model.AlertStatusActive && a.Event == model.AlertEventFlood {
				alertCopy := a
				activeAfterSecondDanger = &alertCopy
				break
			}
		}
		if activeAfterSecondDanger == nil {
			t.Fatal("Expected active danger alert to exist after second danger reading")
		}
		if activeAfterSecondDanger.ID != dangerAlert.ID {
			t.Fatal("Expected second danger reading to respect danger cooldown and reuse current alert")
		}
	})

	t.Run("Active danger escalates immediately to critical and switches to critical cooldown", func(t *testing.T) {
		ctx := engine.ctx

		uniqueDeviceStr := fmt.Sprintf("TEST-DEV-ALERT-DANGER-CRITICAL-%d", time.Now().UnixNano())
		// Unique device IDs keep runs isolated when tests share a real integration DB.

		var deviceID string
		err := engine.db.QueryRow(ctx, `
			INSERT INTO devices (device_id, location, status, threshold, metadata)
			VALUES ($1, ST_SetSRID(ST_MakePoint($2, $3), 4326), $4, $5, $6)
			RETURNING id
		`, uniqueDeviceStr, 100.0, 10.0, "active", `{"danger": 1.5, "info": 3.0, "safe": 4.0}`, `{"notify_radius": 5.0, "rain_detection_enabled": true}`).Scan(&deviceID)
		if err != nil {
			t.Fatalf("Failed to insert device: %v", err)
		}

		device := &model.Device{
			ID:       deviceID,
			DeviceID: uniqueDeviceStr,
			Threshold: model.Threshold{
				Danger: 1.5,
				Info:   3.0,
				Safe:   4.0,
			},
			Metadata: model.Metadata{
				NotifyRadius:         5.0,
				RainDetectionEnabled: true,
			},
			Location: model.Location{Latitude: 10.0, Longitude: 100.0},
		}

		readingDanger := &model.DeviceReading{
			WaterSurfaceDistance: 2.0,
			RainDetected:         false,
		}
		engine.AlertSvc.MonitorReadings(ctx, readingDanger, device)

		alerts, err := engine.AlertSvc.FindAlertsRecent(ctx, 50)
		if err != nil {
			t.Fatalf("Failed to fetch alerts: %v", err)
		}

		var dangerAlert *model.Alert
		for _, a := range alerts {
			if a.Source == deviceID && a.Status == model.AlertStatusActive && a.Event == model.AlertEventFlood {
				alertCopy := a
				dangerAlert = &alertCopy
				break
			}
		}
		if dangerAlert == nil {
			t.Fatal("Expected initial danger alert to be created, none found")
		}
		if dangerAlert.Severity != model.AlertSeverityDanger {
			t.Fatalf("Expected initial alert severity to be danger, got %s", dangerAlert.Severity)
		}

		readingCritical := &model.DeviceReading{
			WaterSurfaceDistance: 1.0,
			RainDetected:         false,
		}
		engine.AlertSvc.MonitorReadings(ctx, readingCritical, device)

		alerts, _ = engine.AlertSvc.FindAlertsRecent(ctx, 50)
		var criticalAlert *model.Alert
		for _, a := range alerts {
			if a.Source == deviceID && a.Status == model.AlertStatusActive && a.Event == model.AlertEventFlood {
				alertCopy := a
				criticalAlert = &alertCopy
				break
			}
		}
		if criticalAlert == nil {
			t.Fatal("Expected critical alert to be created immediately after danger alert")
		}
		if criticalAlert.ID == dangerAlert.ID {
			t.Fatal("Expected a new alert ID when escalating from danger to critical")
		}
		if criticalAlert.Severity != model.AlertSeverityCritical {
			t.Fatalf("Expected escalated alert severity to be critical, got %s", criticalAlert.Severity)
		}

		resolvedDangerAlert, _ := engine.AlertSvc.FindAlertByID(ctx, dangerAlert.ID)
		if resolvedDangerAlert.Status != model.AlertStatusResolved {
			t.Fatalf("Expected danger alert to be resolved after critical escalation, got %s", resolvedDangerAlert.Status)
		}

		engine.AlertSvc.MonitorReadings(ctx, readingCritical, device)

		alerts, _ = engine.AlertSvc.FindAlertsRecent(ctx, 50)
		var activeAfterSecondCritical *model.Alert
		for _, a := range alerts {
			if a.Source == deviceID && a.Status == model.AlertStatusActive && a.Event == model.AlertEventFlood {
				alertCopy := a
				activeAfterSecondCritical = &alertCopy
				break
			}
		}
		if activeAfterSecondCritical == nil {
			t.Fatal("Expected active critical alert to exist after second critical reading")
		}
		if activeAfterSecondCritical.ID != criticalAlert.ID {
			t.Fatal("Expected second critical reading to respect critical cooldown and reuse current critical alert")
		}
	})
}
