// Package client provides wrappers around external service SDKs.
//
// This file contains the Firebase integration layer, exposing typed clients for
// Firebase Authentication, Cloud Messaging (FCM), and Realtime Database. The
// thin wrapper provides a uniform interface and centralized error logging for
// the rest of the application.
package client

import (
	"context"

	firebase "firebase.google.com/go/v4"
	"firebase.google.com/go/v4/auth"
	"firebase.google.com/go/v4/db"
	"firebase.google.com/go/v4/messaging"
	"github.com/fms/fms-server/internal/config"
	"github.com/fms/fms-server/internal/util"
	"google.golang.org/api/iterator"
	"google.golang.org/api/option"
)

// Firebase holds the initialized Firebase application instance.
type Firebase struct {
	app *firebase.App
}

// MessagingClient wraps the Firebase Cloud Messaging client for sending push
// notifications to iOS and Android devices.
type MessagingClient struct {
	client *messaging.Client
}

// AuthClient wraps the Firebase Authentication client for verifying ID tokens,
// managing user accounts, and handling custom claims.
type AuthClient struct {
	client *auth.Client
}

// DatabaseClient wraps the Firebase Realtime Database client used for
// real-time emergency data synchronization.
type DatabaseClient struct {
	client *db.Client
}

// NewFirebaseApp initializes the Firebase application using service account
// credentials. It terminates the process if initialization fails.
func NewFirebaseApp(ctx context.Context, cfg *config.FirebaseConfig) *Firebase {
	log := util.GetLogger()
	config := firebase.Config{ProjectID: cfg.ProjectID, DatabaseURL: cfg.DatabaseURL}
	opt := option.WithCredentialsJSON([]byte(cfg.Credentials))

	app, err := firebase.NewApp(ctx, &config, opt)
	if err != nil {
		log.Fatal().Err(err).Msg("Error initializing firebase app")
	}

	return &Firebase{app}
}

// NewMessagingClient creates a Firebase Cloud Messaging client from the app instance.
func (c *Firebase) NewMessagingClient(ctx context.Context) (*MessagingClient, error) {
	log := util.GetLogger()
	client, err := c.app.Messaging(ctx)
	if err != nil {
		log.Error().Err(err).Msg("Error initializing messaging client")
		return nil, err
	}
	return &MessagingClient{client}, nil
}

// NewAuthClient creates a Firebase Authentication client from the app instance.
func (c *Firebase) NewAuthClient(ctx context.Context) (*AuthClient, error) {
	log := util.GetLogger()
	client, err := c.app.Auth(ctx)
	if err != nil {
		log.Error().Err(err).Msg("Error initializing auth client")
		return nil, err
	}
	return &AuthClient{client}, nil
}

// NewDatabaseClient creates a Firebase Realtime Database client from the app instance.
func (c *Firebase) NewDatabaseClient(ctx context.Context) (*DatabaseClient, error) {
	log := util.GetLogger()
	client, err := c.app.Database(ctx)
	if err != nil {
		log.Error().Err(err).Msg("Error initializing database client")
		return nil, err
	}
	return &DatabaseClient{client}, nil
}

// VerifyIDToken validates a Firebase ID token and returns the decoded token claims.
func (c *AuthClient) VerifyIDToken(ctx context.Context, idToken string) (*auth.Token, error) {
	token, err := c.client.VerifyIDToken(ctx, idToken)
	if err != nil {
		return nil, err
	}
	return token, nil
}

// GetUserByEmail looks up a Firebase Auth user by their email address.
func (c *AuthClient) GetUserByEmail(ctx context.Context, email string) (*auth.UserRecord, error) {
	return c.client.GetUserByEmail(ctx, email)
}

// CreateUser creates a new Firebase Auth user from the given user creation parameters.
func (c *AuthClient) CreateUser(ctx context.Context, user *auth.UserToCreate) (*auth.UserRecord, error) {
	return c.client.CreateUser(ctx, user)
}

// UpdateUser updates an existing Firebase Auth user identified by UID.
func (c *AuthClient) UpdateUser(ctx context.Context, uid string, user *auth.UserToUpdate) (*auth.UserRecord, error) {
	return c.client.UpdateUser(ctx, uid, user)
}

// SetCustomUserClaims sets custom claims on a user's token for role-based access control.
func (c *AuthClient) SetCustomUserClaims(ctx context.Context, uid string, claims map[string]interface{}) error {
	return c.client.SetCustomUserClaims(ctx, uid, claims)
}

// ListUserUIDs iterates over all Firebase Auth users and returns their UIDs.
// Intended for admin operations like full-environment cleanup.
func (c *AuthClient) ListUserUIDs(ctx context.Context) ([]string, error) {
	iter := c.client.Users(ctx, "")
	uids := make([]string, 0)

	for {
		user, err := iter.Next()
		if err == iterator.Done {
			break
		}
		if err != nil {
			return nil, err
		}

		uids = append(uids, user.UID)
	}

	return uids, nil
}

// DeleteUsers deletes a batch of Firebase Auth users by UID.
func (c *AuthClient) DeleteUsers(ctx context.Context, uids []string) (*auth.DeleteUsersResult, error) {
	return c.client.DeleteUsers(ctx, uids)
}

// Set writes a value to the given path in the Firebase Realtime Database.
func (c *DatabaseClient) Set(ctx context.Context, path string, value interface{}) error {
	ref := c.client.NewRef(path)
	if err := ref.Set(ctx, value); err != nil {
		return err
	}
	return nil
}

// Remove deletes data at the given path in the Firebase Realtime Database.
func (c *DatabaseClient) Remove(ctx context.Context, path string) error {
	ref := c.client.NewRef(path)
	if err := ref.Delete(ctx); err != nil {
		return err
	}
	return nil
}

// Clear deletes the entire Firebase Realtime Database tree (root path).
func (c *DatabaseClient) Clear(ctx context.Context) error {
	ref := c.client.NewRef("")
	if err := ref.Delete(ctx); err != nil {
		return err
	}
	return nil
}

// SendNotification sends a push notification to a single device identified by
// its FCM token. The notification includes both a display payload and a data
// payload, with platform-specific configuration for Android (high priority,
// "flood_alerts" channel) and iOS (default sound, content-available flag).
//
// Extra data maps are merged into the data payload for downstream app routing
// (e.g. emergency_id, team_id, type).
func (c *MessagingClient) SendNotification(ctx context.Context, token string, title string, body string, extraData ...map[string]string) error {
	data := map[string]string{
		"title":        title,
		"body":         body,
		"click_action": "FLUTTER_NOTIFICATION_CLICK",
	}
	// Merge extra data into the payload (e.g. emergency_id, team_id, type)
	for _, extra := range extraData {
		for k, v := range extra {
			data[k] = v
		}
	}

	_, err := c.client.Send(ctx, &messaging.Message{
		// Notification payload - triggers system notification display
		Notification: &messaging.Notification{
			Title: title,
			Body:  body,
		},
		// Data payload - available to the app for custom handling
		Data: data,
		// Android-specific configuration
		Android: &messaging.AndroidConfig{
			Priority: "high",
			Notification: &messaging.AndroidNotification{
				ChannelID: "flood_alerts",
				Priority:  messaging.PriorityHigh,
				Sound:     "default",
			},
		},
		// iOS-specific configuration
		APNS: &messaging.APNSConfig{
			Payload: &messaging.APNSPayload{
				Aps: &messaging.Aps{
					Alert: &messaging.ApsAlert{
						Title: title,
						Body:  body,
					},
					Sound:            "default",
					ContentAvailable: true,
				},
			},
		},
		Token: token,
	})
	if err != nil {
		return err
	}
	return nil
}

// SendBroadcastNotification sends a notification to all subscribers of the
// "broadcast" FCM topic.
func (c *MessagingClient) SendBroadcastNotification(ctx context.Context, title string, body string) error {
	err := c.SendTopicNotification(ctx, "broadcast", title, body)
	if err != nil {
		return err
	}
	return nil
}

// SendMulticastNotification sends a push notification to multiple devices at
// once using their FCM tokens. Uses SendEachForMulticast for individual delivery
// status per token.
func (c *MessagingClient) SendMulticastNotification(ctx context.Context, tokens []string, title string, body string, extraData ...map[string]string) error {
	data := map[string]string{
		"title":        title,
		"body":         body,
		"click_action": "FLUTTER_NOTIFICATION_CLICK",
	}
	// Merge extra data into the payload (e.g. emergency_id, team_id, type)
	for _, extra := range extraData {
		for k, v := range extra {
			data[k] = v
		}
	}

	_, err := c.client.SendEachForMulticast(ctx, &messaging.MulticastMessage{
		Notification: &messaging.Notification{
			Title: title,
			Body:  body,
		},
		Data: data,
		Android: &messaging.AndroidConfig{
			Priority: "high",
			Notification: &messaging.AndroidNotification{
				ChannelID: "flood_alerts",
				Priority:  messaging.PriorityHigh,
				Sound:     "default",
			},
		},
		APNS: &messaging.APNSConfig{
			Payload: &messaging.APNSPayload{
				Aps: &messaging.Aps{
					Alert: &messaging.ApsAlert{
						Title: title,
						Body:  body,
					},
					Sound:            "default",
					ContentAvailable: true,
				},
			},
		},
		Tokens: tokens,
	})
	if err != nil {
		return err
	}
	return nil
}

// SendTopicNotification sends a notification to all FCM subscribers of the given topic.
func (c *MessagingClient) SendTopicNotification(ctx context.Context, topic string, title string, body string) error {
	_, err := c.client.Send(ctx, &messaging.Message{
		Notification: &messaging.Notification{
			Title: title,
			Body:  body,
		},
		Data: map[string]string{
			"title":        title,
			"body":         body,
			"click_action": "FLUTTER_NOTIFICATION_CLICK",
		},
		Android: &messaging.AndroidConfig{
			Priority: "high",
			Notification: &messaging.AndroidNotification{
				ChannelID: "flood_alerts",
				Priority:  messaging.PriorityHigh,
				Sound:     "default",
			},
		},
		APNS: &messaging.APNSConfig{
			Payload: &messaging.APNSPayload{
				Aps: &messaging.Aps{
					Alert: &messaging.ApsAlert{
						Title: title,
						Body:  body,
					},
					Sound:            "default",
					ContentAvailable: true,
				},
			},
		},
		Topic: topic,
	})
	if err != nil {
		return err
	}
	return nil
}
