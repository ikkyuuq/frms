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

type Firebase struct {
	app *firebase.App
}

type MessagingClient struct {
	client *messaging.Client
}

type AuthClient struct {
	client *auth.Client
}

type DatabaseClient struct {
	client *db.Client
}

func NewFirebaseApp(ctx context.Context, cfg *config.FirebaseConfig) *Firebase {
	log := util.GetLogger()
	config := firebase.Config{ProjectID: cfg.ProjectID, DatabaseURL: cfg.DatabaseURL}
	opt := option.WithCredentialsJSON([]byte(cfg.Credentials))

	app, err := firebase.NewApp(ctx, &config, opt)
	if err != nil {
		// Firebase clients are foundational dependencies for auth/RTDB/FCM paths,
		// so startup fails fast instead of running with partial capabilities.
		log.Fatal().Err(err).Msg("Error initializing firebase app")
	}

	return &Firebase{app}
}

func (c *Firebase) NewMessagingClient(ctx context.Context) (*MessagingClient, error) {
	log := util.GetLogger()
	client, err := c.app.Messaging(ctx)
	if err != nil {
		log.Error().Err(err).Msg("Error initializing messaging client")
		return nil, err
	}
	return &MessagingClient{client}, nil
}

func (c *Firebase) NewAuthClient(ctx context.Context) (*AuthClient, error) {
	log := util.GetLogger()
	client, err := c.app.Auth(ctx)
	if err != nil {
		log.Error().Err(err).Msg("Error initializing auth client")
		return nil, err
	}
	return &AuthClient{client}, nil
}

func (c *Firebase) NewDatabaseClient(ctx context.Context) (*DatabaseClient, error) {
	log := util.GetLogger()
	client, err := c.app.Database(ctx)
	if err != nil {
		log.Error().Err(err).Msg("Error initializing database client")
		return nil, err
	}
	return &DatabaseClient{client}, nil
}

func (c *AuthClient) VerifyIDToken(ctx context.Context, idToken string) (*auth.Token, error) {
	token, err := c.client.VerifyIDToken(ctx, idToken)
	if err != nil {
		return nil, err
	}
	return token, nil
}

func (c *AuthClient) GetUserByEmail(ctx context.Context, email string) (*auth.UserRecord, error) {
	return c.client.GetUserByEmail(ctx, email)
}

func (c *AuthClient) CreateUser(ctx context.Context, user *auth.UserToCreate) (*auth.UserRecord, error) {
	return c.client.CreateUser(ctx, user)
}

func (c *AuthClient) UpdateUser(ctx context.Context, uid string, user *auth.UserToUpdate) (*auth.UserRecord, error) {
	return c.client.UpdateUser(ctx, uid, user)
}

func (c *AuthClient) SetCustomUserClaims(ctx context.Context, uid string, claims map[string]interface{}) error {
	return c.client.SetCustomUserClaims(ctx, uid, claims)
}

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

func (c *AuthClient) DeleteUsers(ctx context.Context, uids []string) (*auth.DeleteUsersResult, error) {
	return c.client.DeleteUsers(ctx, uids)
}

func (c *DatabaseClient) Set(ctx context.Context, path string, value interface{}) error {
	ref := c.client.NewRef(path)
	if err := ref.Set(ctx, value); err != nil {
		return err
	}
	return nil
}

func (c *DatabaseClient) Remove(ctx context.Context, path string) error {
	ref := c.client.NewRef(path)
	if err := ref.Delete(ctx); err != nil {
		return err
	}
	return nil
}

func (c *DatabaseClient) Clear(ctx context.Context) error {
	ref := c.client.NewRef("")
	// Root delete is intentionally scoped to the configured RTDB instance used by
	// environment cleanup tooling.
	if err := ref.Delete(ctx); err != nil {
		return err
	}
	return nil
}

func (c *MessagingClient) SendNotification(ctx context.Context, token string, title string, body string, extraData ...map[string]string) error {
	data := map[string]string{
		"title":        title,
		"body":         body,
		"click_action": "FLUTTER_NOTIFICATION_CLICK",
	}
	// Merge extra data into the payload (e.g. emergency_id, team_id, type)
	for _, extra := range extraData {
		for k, v := range extra {
			// Caller-supplied keys can override defaults when channel-specific payload
			// fields are required by clients.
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

func (c *MessagingClient) SendBroadcastNotification(ctx context.Context, title string, body string) error {
	err := c.SendTopicNotification(ctx, "broadcast", title, body)
	if err != nil {
		return err
	}
	return nil
}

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

	// SendEachForMulticast provides per-token outcomes so callers can invalidate
	// bad tokens without dropping the whole batch.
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

func (c *MessagingClient) SendTopicNotification(ctx context.Context, topic string, title string, body string) error {
	// Topic sends are used for coarse-grained fan-out (e.g. broadcast) where
	// per-user token selection is unnecessary.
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
