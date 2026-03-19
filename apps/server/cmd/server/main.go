// Package main is the entry point for the FRMS HTTP server.
//
// The server orchestrates the Flood Risk Monitoring and Emergency Response System,
// wiring together all infrastructure clients (Firebase, MQTT, SendGrid, OpenWeatherMap),
// data access layers (repositories), business logic (services), and HTTP routing.
//
// Responsibilities:
//   - Load configuration and initialize structured logging
//   - Establish a PostgreSQL connection pool
//   - Initialize Firebase services (Auth, FCM push notifications, Realtime Database)
//   - Connect to the MQTT broker for IoT device telemetry ingestion
//   - Start background workers (alert engine retry loop, emergency expiry monitor)
//   - Register HTTP routes with role-based access control (RBAC) middleware
//   - Run the HTTP server and perform graceful shutdown on SIGINT/SIGTERM
package main

import (
	"context"
	"encoding/json"
	"net/http"
	"os"
	"os/signal"
	"strings"
	"syscall"
	"time"

	"github.com/fms/fms-server/internal/client"
	"github.com/fms/fms-server/internal/config"
	"github.com/fms/fms-server/internal/database"
	"github.com/fms/fms-server/internal/handler"
	mw "github.com/fms/fms-server/internal/middleware"
	"github.com/fms/fms-server/internal/repository"
	"github.com/fms/fms-server/internal/service"
	"github.com/fms/fms-server/internal/util"
	"github.com/go-chi/chi/v5"
	"github.com/go-chi/chi/v5/middleware"
	"github.com/go-chi/cors"
)

// main initializes all server dependencies, registers routes, starts background
// services, and blocks until an OS signal triggers a graceful shutdown.
func main() {
	cfg, err := config.Load()
	if err != nil {
		panic(err)
	}

	log := util.InitLogger(cfg.App.Env)
	log.Info().
		Str("version", cfg.App.Version).
		Str("environment", cfg.App.Env).
		Msg("Starting FMS Server")

	// Database
	pool, err := database.NewPool(cfg.Database)
	if err != nil {
		log.Fatal().Err(err).Msg("Failed to initialize database pool")
	}
	defer pool.Close()
	log.Info().Msg("Database connection pool established")

	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()

	// Firebase
	firebaseApp := client.NewFirebaseApp(ctx, &cfg.Firebase)

	authClient, err := firebaseApp.NewAuthClient(ctx)
	if err != nil {
		log.Fatal().Err(err).Msg("Failed to initialize Firebase Auth client - cannot start without auth")
	}

	messagingClient, err := firebaseApp.NewMessagingClient(ctx)
	if err != nil {
		log.Error().Err(err).Msg("Failed to initialize FCM client - push notifications will be disabled")
	}

	databaseClient, err := firebaseApp.NewDatabaseClient(ctx)
	if err != nil {
		log.Error().Err(err).Msg("Failed to initialize Firebase RTDB client - real-time sync will be disabled")
	}

	// External clients
	openWeatherClient := client.NewOpenWeatherMapClient(&cfg.Weather)
	sendgridClient := client.NewSendGridClient(&cfg.SendGrid)

	// Repositories
	userRepo := repository.NewUserRepository(pool)
	deviceRepo := repository.NewDeviceRepository(pool)
	alertRepo := repository.NewAlertRepository(pool)
	notificationRepo := repository.NewNotificationRepository(pool)
	endpointRepo := repository.NewNotificationEndpointRepository(pool)
	emergencyRepo := repository.NewEmergencyRepository(pool)
	teamRepo := repository.NewTeamRepository(pool)
	authorityRepo := repository.NewAuthorityRepository(pool)

	// Services
	userService := service.NewUserService(userRepo)
	deviceService := service.NewDeviceService(deviceRepo)
	weatherService := service.NewWeatherService(openWeatherClient)
	authService := service.NewAuthService(userRepo, endpointRepo, authClient)
	teamService := service.NewTeamService(teamRepo, userRepo, authorityRepo, pool)
	authorityService := service.NewAuthorityService(authorityRepo, userRepo, teamRepo)

	// Notification channels
	channelRegistry := service.NewChannelRegistry()
	if messagingClient != nil {
		channelRegistry.Register(service.NewFCMChannel(messagingClient, endpointRepo))
		log.Info().Msg("FCM push notification channel registered")
	}
	if sendgridClient != nil {
		channelRegistry.Register(service.NewEmailChannel(sendgridClient))
		log.Info().Msg("SendGrid email notification channel registered")
	}

	notificationService := service.NewNotificationService(userService, notificationRepo, endpointRepo, channelRegistry)
	alertDispatcher := service.NewAlertDispatcher(notificationService)
	alertService := service.NewAlertService(deviceRepo, alertRepo, alertDispatcher)
	emergencyService := service.NewEmergencyService(databaseClient, emergencyRepo, teamRepo, authorityRepo, alertService, notificationService)
	emergencyService.StartExpiryWorker(ctx)

	// MQTT
	mqttService := service.NewMQTTService(deviceRepo, alertService, &cfg.MQTT, databaseClient)
	if err := mqttService.Start(ctx); err != nil {
		log.Fatal().Err(err).Msg("Failed to start MQTT service")
	}
	defer mqttService.Stop()

	// Alert engine (background retry for pending alerts)
	alertEngine := service.NewAlertEngine(alertRepo, alertService)
	go alertEngine.Start(ctx)

	// Satellite
	satelliteService := service.NewSatelliteService(&cfg.Mapbox)

	// Handlers
	authHandler := handler.NewAuthHandler(authService)
	userHandler := handler.NewUserHandler(userService)
	deviceHandler := handler.NewDeviceHandler(deviceService)
	weatherHandler := handler.NewWeatherHandler(weatherService)
	satelliteHandler := handler.NewSatelliteHandler(satelliteService)
	alertHandler := handler.NewAlertHandler(alertService)
	notificationHandler := handler.NewNotificationHandler(notificationService)
	emergencyHandler := handler.NewEmergencyHandler(emergencyService, userService)
	teamHandler := handler.NewTeamHandler(teamService)
	authorityHandler := handler.NewAuthorityHandler(authorityService)

	// Router
	r := chi.NewRouter()
	r.Use(middleware.Logger)
	r.Use(middleware.Recoverer)
	r.Use(middleware.RequestID)
	r.Use(mw.NewRateLimiter(100, time.Minute).Middleware)
	r.Use(func(next http.Handler) http.Handler {
		return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			if r.Method == http.MethodPost || r.Method == http.MethodPut || r.Method == http.MethodPatch {
				r.Body = http.MaxBytesReader(w, r.Body, 1<<20) // 1MB limit
			}
			next.ServeHTTP(w, r)
		})
	})

	allowedOrigins := []string{}
	if origins := os.Getenv("ALLOWED_ORIGINS"); origins != "" {
		allowedOrigins = strings.Split(origins, ",")
	}
	r.Use(cors.Handler(cors.Options{
		AllowedOrigins:   allowedOrigins,
		AllowedMethods:   []string{"GET", "POST", "PUT", "DELETE", "OPTIONS", "PATCH"},
		AllowedHeaders:   []string{"Accept", "Authorization", "Content-Type", "X-Requested-With"},
		ExposedHeaders:   []string{"Link", "X-Total-Count"},
		AllowCredentials: true,
		MaxAge:           300,
	}))

	// Redirect to the frontend
	r.Get("/", func(w http.ResponseWriter, r *http.Request) {
		http.Redirect(w, r, util.GetEnv("REDIRECT_URL", ""), http.StatusMovedPermanently)
	})

	// Health check
	r.Get("/api/v1/health", func(w http.ResponseWriter, r *http.Request) {
		dbStatus := "ok"
		if err := pool.Ping(r.Context()); err != nil {
			dbStatus = "error"
		}

		status := "ok"
		httpStatus := http.StatusOK
		if dbStatus != "ok" {
			status = "degraded"
			httpStatus = http.StatusServiceUnavailable
		}

		w.Header().Set("Content-Type", "application/json")
		w.WriteHeader(httpStatus)
		json.NewEncoder(w).Encode(map[string]any{
			"timestamp":   time.Now().Format(time.RFC3339),
			"status":      status,
			"version":     cfg.App.Version,
			"environment": cfg.App.Env,
			"success":     status == "ok",
			"dependencies": map[string]string{
				"database": dbStatus,
			},
		})
	})

	// ============================================================
	// PUBLIC ROUTES (no auth)
	// ============================================================
	r.Post("/api/v1/auth/firebase", authHandler.FirebaseAuth)
	r.Get("/api/v1/weather/tiles/precipitation/{z}/{x}/{y}", weatherHandler.GetPrecipitationTile)
	r.Get("/api/v1/map/satellite/{lat}/{lng}", satelliteHandler.GetSatelliteThumbnail)

	// ============================================================
	// PROTECTED ROUTES (requires Firebase auth)
	// ============================================================
	r.Group(func(r chi.Router) {
		r.Use(mw.AuthMiddleware(authService))

		// --- Self-service: any authenticated user ---

		// Auth / profile
		r.Get("/api/v1/auth/me", authHandler.GetMe)
		r.Put("/api/v1/auth/device-token", authHandler.RegisterDeviceToken)
		r.Delete("/api/v1/auth/device-token", authHandler.DeleteDeviceToken)

		// User settings (all use auth context)
		r.Get("/api/v1/user/settings", userHandler.GetPreferences)
		r.Put("/api/v1/user/location", userHandler.UpdateLocation)
		r.Put("/api/v1/user/settings/notify-radius", userHandler.UpdateNotifyRadius)
		r.Put("/api/v1/user/settings/notifications", userHandler.UpdateNotificationChannelPreferences)
		r.Put("/api/v1/user/settings/severity", userHandler.UpdatePreferences)

		// Devices (read-only for all authenticated users)
		r.Get("/api/v1/devices", deviceHandler.GetAllDevices)
		r.Get("/api/v1/devices/{id}", deviceHandler.GetDeviceByID)
		r.Get("/api/v1/devices/{device_id}/readings", deviceHandler.GetDeviceReadings)
		r.Get("/api/v1/devices/{device_id}/readings/latest", deviceHandler.GetDeviceLatestReading)

		// Alerts (read-only for all)
		r.Get("/api/v1/alert/{alert_id}", alertHandler.GetAlertByID)
		r.Get("/api/v1/alert/recent", alertHandler.GetRecentAlerts)

		// Emergency — user endpoints (any authenticated user)
		r.Post("/api/v1/emergency/trigger", emergencyHandler.TriggerEmergency)
		r.Get("/api/v1/emergency/mine", emergencyHandler.GetMyEmergency)
		r.Post("/api/v1/emergency/cancel", emergencyHandler.CancelEmergency)
		r.Get("/api/v1/emergency", emergencyHandler.GetNearbyEmergency)              // visible to all
		r.Get("/api/v1/emergency/{emergency_id}", emergencyHandler.GetEmergencyByID) // detail with event log

		// Notifications (all scoped to authenticated user via context)
		r.Get("/api/v1/notifications", notificationHandler.GetUserNotifications)
		r.Get("/api/v1/notifications/unread-count", notificationHandler.GetUnreadCount)
		r.Put("/api/v1/notifications/mark-all-read", notificationHandler.MarkAllAsRead)
		r.Get("/api/v1/notifications/{id}", notificationHandler.GetNotificationsByID)
		r.Put("/api/v1/notifications/{id}/read", notificationHandler.MarkAsRead)

		// My teams (any authenticated user can see their own teams)
		r.Get("/api/v1/teams/mine", teamHandler.GetMyTeams)

		// Weather (protected for usage tracking)
		r.Get("/api/v1/weather/{lat}/{lon}", weatherHandler.GetWeather)
		r.Get("/api/v1/weather/current/{lat}/{lon}", weatherHandler.GetCurrentWeather)
		r.Get("/api/v1/weather/hourly/{lat}/{lon}", weatherHandler.GetHourlyWeather)
		r.Get("/api/v1/weather/daily/{lat}/{lon}", weatherHandler.GetDailyWeather)

		// --- Authority routes (responder, responder_admin, admin) ---
		// These are for team members who have been assigned emergencies by admin
		r.Group(func(r chi.Router) {
			r.Use(mw.RequireAuthority())

			// Team actions: accept, reject, dispatch (team leads only)
			r.Post("/api/v1/emergency/{emergency_id}/team-accept", emergencyHandler.AcceptByTeam)
			r.Post("/api/v1/emergency/{emergency_id}/team-reject", emergencyHandler.RejectByTeam)

			r.Post("/api/v1/emergency/{emergency_id}/status", emergencyHandler.UpdateEmergencyStatus)
			r.Post("/api/v1/emergency/{emergency_id}/resolve", emergencyHandler.ResolveEmergency)
			r.Post("/api/v1/emergency/{emergency_id}/notes", emergencyHandler.AddEmergencyNote)
		})

		// --- Admin authority routes (responder_admin, admin) ---
		// Only admins can accept emergencies and assign to teams
		r.Group(func(r chi.Router) {
			r.Use(mw.RequireResponderAdmin())

			// Admin controls the workflow: accept, assign
			// Workflow: pending -> accepted -> assigned -> dispatched -> resolved
			r.Post("/api/v1/emergency/{emergency_id}/accept", emergencyHandler.AcceptEmergency)
			r.Post("/api/v1/emergency/{emergency_id}/assign", emergencyHandler.AssignEmergency)
			r.Post("/api/v1/emergency/{emergency_id}/cancel-acceptance", emergencyHandler.CancelAuthorityAcceptance)
			r.Get("/api/v1/emergency/dashboard", emergencyHandler.GetDashboard)

			// Team management (responder_admin can create teams under their authority)
			r.Get("/api/v1/teams", teamHandler.ListTeams)
			r.Post("/api/v1/teams", teamHandler.CreateTeam)
			r.Get("/api/v1/teams/{id}", teamHandler.GetTeam)
			r.Put("/api/v1/teams/{id}", teamHandler.UpdateTeam)
			r.Delete("/api/v1/teams/{id}", teamHandler.DeleteTeam)
			r.Get("/api/v1/teams/{id}/members", teamHandler.GetMembers)
			r.Post("/api/v1/teams/{id}/members", teamHandler.AddMember)
			r.Put("/api/v1/teams/{id}/members/{user_id}", teamHandler.UpdateMember)
			r.Delete("/api/v1/teams/{id}/members/{user_id}", teamHandler.RemoveMember)
		})

		// --- Super admin routes ---
		r.Group(func(r chi.Router) {
			r.Use(mw.RequireAdmin())

			r.Put("/api/v1/users/{id}/role", authHandler.AssignRole)

			// Authority management (admin only)
			r.Post("/api/v1/authorities", authorityHandler.CreateAuthority)
			r.Get("/api/v1/authorities", authorityHandler.ListAuthorities)
			r.Get("/api/v1/authorities/{id}", authorityHandler.GetAuthority)
			r.Put("/api/v1/authorities/{id}", authorityHandler.UpdateAuthority)
			r.Delete("/api/v1/authorities/{id}", authorityHandler.DeleteAuthority)
			r.Post("/api/v1/authorities/{id}/assign-admin", authorityHandler.AssignAdmin)
			r.Delete("/api/v1/authorities/{id}/admin", authorityHandler.RemoveAdmin)
		})

		// Authority admin routes (responder_admin and admin)
		r.Group(func(r chi.Router) {
			r.Use(mw.RequireResponderAdmin())

			// Get authority managed by this admin
			r.Get("/api/v1/authorities/mine", authorityHandler.GetMyAuthority)
			r.Get("/api/v1/authorities/mine-all", authorityHandler.GetMyAuthorities)
		})
	})

	// HTTP server
	server := &http.Server{
		Addr:         cfg.Server.Host + ":" + cfg.Server.Port,
		WriteTimeout: cfg.Server.WriteTimeout,
		ReadTimeout:  cfg.Server.ReadTimeout,
		IdleTimeout:  cfg.Server.IdleTimeout,
		Handler:      r,
	}

	go func() {
		log.Info().Str("address", server.Addr).Msg("HTTP server starting")
		if err := server.ListenAndServe(); err != nil && err != http.ErrServerClosed {
			log.Fatal().Err(err).Msg("HTTP server failed")
		}
	}()

	// Graceful shutdown
	quit := make(chan os.Signal, 1)
	signal.Notify(quit, syscall.SIGINT, syscall.SIGTERM)
	<-quit

	log.Warn().Msg("Shutdown signal received")

	shutdownCtx, shutdownCancel := context.WithTimeout(context.Background(), cfg.Server.ShutdownTimeout)
	defer shutdownCancel()

	if err := server.Shutdown(shutdownCtx); err != nil {
		log.Error().Err(err).Msg("Server forced to shutdown")
	} else {
		log.Info().Msg("Server gracefully stopped")
	}
}
