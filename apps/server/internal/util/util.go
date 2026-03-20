package util

import (
	"crypto/tls"
	"crypto/x509"

	"github.com/fms/fms-server/internal/model"
)

// CreateSeverity determines alert severity based on configured fixed distance thresholds.
func CreateSeverity(distance float64, threshold model.Threshold) model.AlertSeverity {
	if !threshold.IsConfigured() {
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
	return levels[s]
}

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
