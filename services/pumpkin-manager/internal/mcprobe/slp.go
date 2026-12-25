package mcprobe

import (
	"bufio"
	"bytes"
	"context"
	"encoding/binary"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net"
	"strconv"
	"time"
)

const (
	// protocolVersion is a standard modern Java Edition protocol version for SLP handshakes.
	protocolVersion = 767
	// maxPacketBytes caps response payload size to guard against malformed responses.
	maxPacketBytes = 64 * 1024
)

// Prober verifies that a Minecraft Java Edition server accepts Server List Ping requests.
type Prober interface {
	Probe(ctx context.Context, host string, port int) error
}

// TCPProber performs active Minecraft Java Edition Server List Ping (SLP) checks over TCP.
type TCPProber struct {
	Timeout time.Duration
	Dialer  *net.Dialer
}

// NewTCPProber returns a TCPProber using the given per-probe timeout.
func NewTCPProber(timeout time.Duration) *TCPProber {
	if timeout <= 0 {
		timeout = 2 * time.Second
	}
	return &TCPProber{
		Timeout: timeout,
		Dialer:  &net.Dialer{Timeout: timeout},
	}
}

// Probe performs a Minecraft Java Edition SLP handshake (0x00) + status request (0x00)
// and validates that a well-formed JSON status response is returned.
func (p *TCPProber) Probe(ctx context.Context, host string, port int) error {
	if host == "" {
		return errors.New("empty host")
	}
	if port < 1 || port > 65535 {
		return fmt.Errorf("invalid port %d", port)
	}

	probeCtx, cancel := context.WithTimeout(ctx, p.Timeout)
	defer cancel()

	dialer := p.Dialer
	if dialer == nil {
		dialer = &net.Dialer{Timeout: p.Timeout}
	}

	addr := net.JoinHostPort(host, strconv.Itoa(port))
	conn, err := dialer.DialContext(probeCtx, "tcp", addr)
	if err != nil {
		return fmt.Errorf("dial minecraft server: %w", err)
	}
	defer conn.Close()

	if deadline, ok := probeCtx.Deadline(); ok {
		_ = conn.SetDeadline(deadline)
	}

	if err := writeHandshake(conn, host, uint16(port)); err != nil {
		return fmt.Errorf("write slp handshake: %w", err)
	}
	// Status Request packet: length=1, packetID=0x00.
	if _, err := conn.Write([]byte{0x01, 0x00}); err != nil {
		return fmt.Errorf("write slp status request: %w", err)
	}

	r := bufio.NewReader(conn)
	packetLen, err := readVarInt(r)
	if err != nil {
		return fmt.Errorf("read slp packet length: %w", err)
	}
	if packetLen <= 0 || packetLen > maxPacketBytes {
		return fmt.Errorf("invalid slp packet length: %d", packetLen)
	}

	payload := make([]byte, packetLen)
	if _, err := io.ReadFull(r, payload); err != nil {
		return fmt.Errorf("read slp packet payload: %w", err)
	}

	pr := bytes.NewReader(payload)
	packetID, err := readVarInt(pr)
	if err != nil {
		return fmt.Errorf("read slp packet id: %w", err)
	}
	if packetID != 0x00 {
		return fmt.Errorf("unexpected slp packet id: 0x%02x", packetID)
	}

	jsonLen, err := readVarInt(pr)
	if err != nil {
		return fmt.Errorf("read slp json length: %w", err)
	}
	if jsonLen <= 0 || jsonLen > pr.Len() {
		return fmt.Errorf("invalid slp json length: %d", jsonLen)
	}

	jsonBytes := make([]byte, jsonLen)
	if _, err := io.ReadFull(pr, jsonBytes); err != nil {
		return fmt.Errorf("read slp json payload: %w", err)
	}

	var status map[string]any
	if err := json.Unmarshal(jsonBytes, &status); err != nil {
		return fmt.Errorf("decode slp status json: %w", err)
	}
	if _, hasVersion := status["version"]; !hasVersion {
		if _, hasPlayers := status["players"]; !hasPlayers {
			return errors.New("slp status json missing expected minecraft fields")
		}
	}
	return nil
}

func writeHandshake(w io.Writer, host string, port uint16) error {
	var body bytes.Buffer
	writeVarInt(&body, 0x00)            // Packet ID: Handshake
	writeVarInt(&body, protocolVersion) // Protocol Version
	writeVarInt(&body, len(host))       // Server Address length
	body.WriteString(host)              // Server Address
	if err := binary.Write(&body, binary.BigEndian, port); err != nil {
		return err
	}
	writeVarInt(&body, 1) // Next State: Status

	var frame bytes.Buffer
	writeVarInt(&frame, body.Len())
	frame.Write(body.Bytes())
	_, err := w.Write(frame.Bytes())
	return err
}

func writeVarInt(buf *bytes.Buffer, value int) {
	u := uint32(value)
	for {
		b := byte(u & 0x7F)
		u >>= 7
		if u != 0 {
			b |= 0x80
		}
		buf.WriteByte(b)
		if u == 0 {
			return
		}
	}
}

func readVarInt(r io.ByteReader) (int, error) {
	var numRead uint
	var result uint32
	for {
		b, err := r.ReadByte()
		if err != nil {
			return 0, err
		}
		result |= uint32(b&0x7F) << (7 * numRead)
		numRead++
		if numRead > 5 {
			return 0, errors.New("varint too big")
		}
		if (b & 0x80) == 0 {
			break
		}
	}
	return int(int32(result)), nil
}
