package util

import (
	"crypto/tls"
	"crypto/x509"

	"github.com/fms/fms-server/internal/model"
)

// calculateSeverity determines alert severity based on water level ratio to threshold.
func CalculateSeverity(waterLevel, threshold float64) model.AlertSeverity {
	ratio := waterLevel / threshold
	switch {
	case ratio >= 1.5:
		return model.AlertSeverityCritical
	case ratio >= 1.25:
		return model.AlertSeverityDanger
	case ratio >= 1.1:
		return model.AlertSeverityWarning
	default:
		return model.AlertSeverityInfo
	}
}

func SeverityLevel(s model.AlertSeverity) int {
	levels := map[model.AlertSeverity]int{
		model.AlertSeverityInfo:     1,
		model.AlertSeverityWarning:  2,
		model.AlertSeverityDanger:   3,
		model.AlertSeverityCritical: 4,
	}
	return levels[s]
}

func LoadTLSConfig(ca []byte) *tls.Config {
	tlsConfig := &tls.Config{
		InsecureSkipVerify: false,
	}

	if ca != nil {
		// Only add custom CA if provided
		certpool, _ := x509.SystemCertPool()
		certpool.AppendCertsFromPEM(ca)
		tlsConfig.RootCAs = certpool
	}

	return tlsConfig
}
