// Package util provides shared helper functions and common infrastructure.
//
// This file contains alert severity classification based on distance thresholds
// and a TLS configuration loader for secure MQTT and database connections.
package util

import (
	"crypto/tls"
	"crypto/x509"

	"github.com/fms/fms-server/internal/model"
)

// CreateSeverity determines alert severity based on configured fixed distance
// thresholds. Returns an empty severity if the threshold is not configured or
// the distance exceeds all threshold bands.
//
// Distance bands (evaluated closest-first):
//   - distance < Danger  → Critical
//   - distance < Info    → Danger
//   - distance < Safe    → Info
//   - otherwise          → "" (no alert)
func CreateSeverity(distance float64, threshold model.Threshold) model.AlertSeverity {
	if !threshold.IsConfigured() {
		return ""
	}

	if distance < threshold.Danger {
		return model.AlertSeverityCritical
	}
	if distance < threshold.Info {
		return model.AlertSeverityDanger
	}
	if distance < threshold.Safe {
		return model.AlertSeverityInfo
	}
	return ""
}

// SeverityLevel maps a severity to a numeric ordering for sorting and comparison.
// Higher values indicate greater severity. Returns 0 for unknown severities.
func SeverityLevel(s model.AlertSeverity) int {
	levels := map[model.AlertSeverity]int{
		model.AlertSeverityInfo:     1,
		model.AlertSeverityDanger:   2,
		model.AlertSeverityCritical: 3,
	}
	return levels[s]
}

// LoadTLSConfig builds a TLS configuration using the system certificate pool
// augmented with any additional CA certificate bytes provided. If ca is nil,
// only the system trust store is used. InsecureSkipVerify is always disabled.
func LoadTLSConfig(ca []byte) *tls.Config {
	tlsConfig := &tls.Config{
		InsecureSkipVerify: false,
	}

	if ca != nil {
		certpool, err := x509.SystemCertPool()
		if err != nil || certpool == nil {
			certpool = x509.NewCertPool()
		}
		certpool.AppendCertsFromPEM(ca)
		tlsConfig.RootCAs = certpool
	}

	return tlsConfig
}
