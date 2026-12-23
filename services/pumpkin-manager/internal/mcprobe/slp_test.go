package mcprobe

import (
	"bufio"
	"bytes"
	"context"
	"encoding/binary"
	"io"
	"net"
	"strconv"
	"testing"
	"time"
)

func startMockSLPServer(t *testing.T, handler func(conn net.Conn)) (string, int) {
	t.Helper()
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatalf("listen tcp: %v", err)
	}
	t.Cleanup(func() { _ = ln.Close() })

	go func() {
		for {
			conn, err := ln.Accept()
			if err != nil {
				return
			}
			go func(c net.Conn) {
				defer c.Close()
				handler(c)
			}(conn)
		}
	}()

	host, portStr, err := net.SplitHostPort(ln.Addr().String())
	if err != nil {
		t.Fatalf("split host port: %v", err)
	}
	port, err := strconv.Atoi(portStr)
	if err != nil {
		t.Fatalf("parse port: %v", err)
	}
	return host, port
}

func writeSLPResponse(w io.Writer, packetID int, jsonPayload string) error {
	var body bytes.Buffer
	writeVarInt(&body, packetID)
	writeVarInt(&body, len(jsonPayload))
	body.WriteString(jsonPayload)

	var frame bytes.Buffer
	writeVarInt(&frame, body.Len())
	frame.Write(body.Bytes())
	_, err := w.Write(frame.Bytes())
	return err
}

func readClientHandshakeAndStatusReq(r *bufio.Reader) (string, uint16, int, error) {
	hsLen, err := readVarInt(r)
	if err != nil {
		return "", 0, 0, err
	}
	hsPayload := make([]byte, hsLen)
	if _, err := io.ReadFull(r, hsPayload); err != nil {
		return "", 0, 0, err
	}
	pr := bytes.NewReader(hsPayload)
	if id, err := readVarInt(pr); err != nil || id != 0x00 {
		return "", 0, 0, io.ErrUnexpectedEOF
	}
	if _, err := readVarInt(pr); err != nil {
		return "", 0, 0, err
	}
	addrLen, err := readVarInt(pr)
	if err != nil {
		return "", 0, 0, err
	}
	addrBytes := make([]byte, addrLen)
	if _, err := io.ReadFull(pr, addrBytes); err != nil {
		return "", 0, 0, err
	}
	var port uint16
	if err := binary.Read(pr, binary.BigEndian, &port); err != nil {
		return "", 0, 0, err
	}
	nextState, err := readVarInt(pr)
	if err != nil {
		return "", 0, 0, err
	}

	reqLen, err := readVarInt(r)
	if err != nil || reqLen != 1 {
		return "", 0, 0, io.ErrUnexpectedEOF
	}
	reqID, err := readVarInt(r)
	if err != nil || reqID != 0x00 {
		return "", 0, 0, io.ErrUnexpectedEOF
	}
	return string(addrBytes), port, nextState, nil
}

func TestTCPProberSuccess(t *testing.T) {
	var gotHost string
	var gotPort uint16
	var gotNextState int
	done := make(chan struct{}, 1)

	host, port := startMockSLPServer(t, func(conn net.Conn) {
		r := bufio.NewReader(conn)
		h, p, ns, err := readClientHandshakeAndStatusReq(r)
		if err != nil {
			return
		}
		gotHost, gotPort, gotNextState = h, p, ns
		_ = writeSLPResponse(conn, 0x00, `{"version":{"name":"1.21.4","protocol":769},"players":{"max":20,"online":0},"description":{"text":"Pumpkin"}}`)
		done <- struct{}{}
	})

	prober := NewTCPProber(2 * time.Second)
	if err := prober.Probe(context.Background(), host, port); err != nil {
		t.Fatalf("Probe failed: %v", err)
	}
	<-done

	if gotHost != host || int(gotPort) != port || gotNextState != 1 {
		t.Errorf("handshake got (%q, %d, %d), want (%q, %d, 1)", gotHost, gotPort, gotNextState, host, port)
	}
}

func TestTCPProberRejectsInvalidResponses(t *testing.T) {
	tests := []struct {
		name    string
		handler func(conn net.Conn)
	}{
		{
			name: "wrong packet id",
			handler: func(conn net.Conn) {
				r := bufio.NewReader(conn)
				_, _, _, _ = readClientHandshakeAndStatusReq(r)
				_ = writeSLPResponse(conn, 0x01, `{"version":{"name":"1.21.4"}}`)
			},
		},
		{
			name: "invalid json",
			handler: func(conn net.Conn) {
				r := bufio.NewReader(conn)
				_, _, _, _ = readClientHandshakeAndStatusReq(r)
				_ = writeSLPResponse(conn, 0x00, `{not-json`)
			},
		},
		{
			name: "missing minecraft fields",
			handler: func(conn net.Conn) {
				r := bufio.NewReader(conn)
				_, _, _, _ = readClientHandshakeAndStatusReq(r)
				_ = writeSLPResponse(conn, 0x00, `{"hello":"world"}`)
			},
		},
		{
			name: "immediate eof",
			handler: func(conn net.Conn) {
				_ = conn.Close()
			},
		},
	}

	prober := NewTCPProber(time.Second)
	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			host, port := startMockSLPServer(t, tc.handler)
			if err := prober.Probe(context.Background(), host, port); err == nil {
				t.Fatalf("expected Probe error for %s, got nil", tc.name)
			}
		})
	}
}

func TestTCPProberConnectionRefused(t *testing.T) {
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatalf("listen: %v", err)
	}
	_, portStr, _ := net.SplitHostPort(ln.Addr().String())
	port, _ := strconv.Atoi(portStr)
	_ = ln.Close()

	prober := NewTCPProber(500 * time.Millisecond)
	if err := prober.Probe(context.Background(), "127.0.0.1", port); err == nil {
		t.Fatalf("expected error probing closed port")
	}
}
