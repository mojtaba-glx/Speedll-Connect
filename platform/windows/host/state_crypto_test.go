package main

import (
	"bytes"
	"errors"
	"testing"
)

func TestStateFileRoundTripWithProtector(t *testing.T) {
	oldProtect := protectStateFunc
	oldUnprotect := unprotectStateFunc
	defer func() {
		protectStateFunc = oldProtect
		unprotectStateFunc = oldUnprotect
	}()

	protectStateFunc = func(plain []byte) ([]byte, error) {
		return append([]byte("protected:"), plain...), nil
	}
	unprotectStateFunc = func(protected []byte) ([]byte, error) {
		if !bytes.HasPrefix(protected, []byte("protected:")) {
			return nil, errors.New("bad payload")
		}
		return protected[len("protected:"):], nil
	}

	plain := []byte(`{"phase":"disconnected"}`)
	encoded, err := encodeStateFile(plain)
	if err != nil {
		t.Fatalf("encode: %v", err)
	}
	if !bytes.HasPrefix(encoded, stateMagic) {
		t.Fatalf("missing magic prefix: %q", encoded)
	}
	decoded, encrypted, err := decodeStateFile(encoded)
	if err != nil {
		t.Fatalf("decode: %v", err)
	}
	if !encrypted {
		t.Fatal("expected encrypted marker")
	}
	if !bytes.Equal(decoded, plain) {
		t.Fatalf("round trip mismatch: %q", decoded)
	}
}

func TestDecodeLegacyPlaintextState(t *testing.T) {
	plain := []byte(`{"phase":"disconnected"}`)
	decoded, encrypted, err := decodeStateFile(plain)
	if err != nil {
		t.Fatalf("decode: %v", err)
	}
	if encrypted {
		t.Fatal("legacy plaintext must not be marked encrypted")
	}
	if !bytes.Equal(decoded, plain) {
		t.Fatalf("plaintext changed: %q", decoded)
	}
}

func TestEncodeStateFallsBackToPlaintext(t *testing.T) {
	oldProtect := protectStateFunc
	defer func() { protectStateFunc = oldProtect }()
	protectStateFunc = func([]byte) ([]byte, error) { return nil, nil }

	plain := []byte(`{"phase":"disconnected"}`)
	encoded, err := encodeStateFile(plain)
	if err != nil {
		t.Fatalf("encode: %v", err)
	}
	if !bytes.Equal(encoded, plain) {
		t.Fatalf("expected plaintext fallback, got %q", encoded)
	}
}
