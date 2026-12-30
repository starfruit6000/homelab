package dnssync

import (
	"context"
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"net"
	"os"
	"regexp"
	"strings"
	"time"

	"github.com/GoogleCloudPlatform/functions-framework-go/functions"
	cloudevents "github.com/cloudevents/sdk-go/v2"
	"github.com/cloudflare/cloudflare-go/v7"
	"github.com/cloudflare/cloudflare-go/v7/dns"
	"github.com/cloudflare/cloudflare-go/v7/option"
	"google.golang.org/api/compute/v1"
	"google.golang.org/api/secretmanager/v1"
)

var nodeNameRe = regexp.MustCompile(`^[a-z0-9-]+$`)

func init() { functions.CloudEvent("SyncDNS", syncDNS) }

func syncDNS(ctx context.Context, e cloudevents.Event) error {
	var evt struct {
		ProtoPayload struct {
			Status struct {
				Code int `json:"code"`
			} `json:"status"`
			Request struct {
				Target struct {
					Name string `json:"name"`
				} `json:"target"`
			} `json:"request"`
		} `json:"protoPayload"`
	}
	if err := json.Unmarshal(e.Data(), &evt); err != nil || evt.ProtoPayload.Status.Code != 0 || !nodeNameRe.MatchString(evt.ProtoPayload.Request.Target.Name) {
		return nil
	}
	node := evt.ProtoPayload.Request.Target.Name

	computeSvc, err := compute.NewService(ctx)
	if err != nil {
		return err
	}
	list, err := computeSvc.Instances.AggregatedList(os.Getenv("GCP_PROJECT_ID")).
		Filter(fmt.Sprintf("name = %q", node)).Context(ctx).Do()
	if err != nil {
		return err
	}
	var ipv4 string
	for _, scoped := range list.Items {
		for _, inst := range scoped.Instances {
			if len(inst.NetworkInterfaces) > 0 && len(inst.NetworkInterfaces[0].AccessConfigs) > 0 {
				ipv4 = inst.NetworkInterfaces[0].AccessConfigs[0].NatIP
			}
		}
	}
	if ip := net.ParseIP(ipv4); ip == nil || ip.To4() == nil {
		return fmt.Errorf("external IPv4 not found for node %q", node)
	}

	smSvc, err := secretmanager.NewService(ctx)
	if err != nil {
		return err
	}
	sec, err := smSvc.Projects.Secrets.Versions.Access(os.Getenv("CLOUDFLARE_TOKEN_SECRET")).Context(ctx).Do()
	if err != nil {
		return err
	}
	rawToken, err := base64.StdEncoding.DecodeString(sec.Payload.Data)
	if err != nil {
		return err
	}
	token := strings.TrimSpace(string(rawToken))
	if token == "" {
		return errors.New("empty cloudflare api token")
	}

	zoneID := os.Getenv("CLOUDFLARE_ZONE_ID")
	recordID := os.Getenv("CLOUDFLARE_RECORD_ID")
	cf := cloudflare.NewClient(option.WithAPIToken(token))
	eventTime := e.Time().UTC()
	if !eventTime.IsZero() {
		existing, err := cf.DNS.Records.Get(ctx, recordID, dns.RecordGetParams{
			ZoneID: cloudflare.F(zoneID),
		})
		if err != nil {
			return err
		}
		if prev, err := time.Parse(time.RFC3339Nano, existing.Comment); err == nil && !eventTime.After(prev) {
			return nil
		}
	}

	body := dns.ARecordParam{Content: cloudflare.F(ipv4)}
	if !eventTime.IsZero() {
		body.Comment = cloudflare.F(eventTime.Format(time.RFC3339Nano))
	}
	_, err = cf.DNS.Records.Edit(ctx, recordID, dns.RecordEditParams{
		ZoneID: cloudflare.F(zoneID),
		Body:   body,
	})
	return err
}
