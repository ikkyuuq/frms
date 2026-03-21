package util

import (
	"crypto/tls"
	"crypto/x509"

	"github.com/fms/fms-server/internal/model"
)

// CreateSeverity determines alert severity based on configured fixed distance thresholds.
func CreateSeverity(distance float64, threshold model.Threshold) model.AlertSeverity {
	if !threshold.IsConfigured() {
		// Empty severity tells callers to skip alerting until device thresholds are configured.
		return ""
	}

	if distance <= threshold.Danger {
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

func SeverityLevel(s model.AlertSeverity) int {
	levels := map[model.AlertSeverity]int{
		model.AlertSeverityInfo:     1,
		model.AlertSeverityDanger:   2,
		model.AlertSeverityCritical: 3,
	}
	// Unknown severities map to zero so threshold checks fail closed.
	return levels[s]
}

func LoadTLSConfig(ca []byte) *tls.Config {
	tlsConfig := &tls.Config{
		InsecureSkipVerify: false,
	}

	if ca != nil {
		// Extend system trust store instead of replacing it so public CAs continue
		// to validate when a custom broker CA is provided.
		certpool, err := x509.SystemCertPool()
		if err != nil || certpool == nil {
			certpool = x509.NewCertPool()
		}
		certpool.AppendCertsFromPEM(ca)
		tlsConfig.RootCAs = certpool
	}

	return tlsConfig
}
