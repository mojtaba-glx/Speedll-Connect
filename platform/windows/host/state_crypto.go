package main

import "bytes"

var stateMagic = []byte("SPWSTATE1")

var protectStateFunc = protectStateBytes
var unprotectStateFunc = unprotectStateBytes

func encodeStateFile(plain []byte) ([]byte, error) {
	protected, err := protectStateFunc(plain)
	if err != nil {
		return nil, err
	}
	if protected == nil {
		return plain, nil
	}
	encoded := make([]byte, 0, len(stateMagic)+len(protected))
	encoded = append(encoded, stateMagic...)
	encoded = append(encoded, protected...)
	return encoded, nil
}

func decodeStateFile(raw []byte) ([]byte, bool, error) {
	if bytes.HasPrefix(raw, stateMagic) {
		plain, err := unprotectStateFunc(raw[len(stateMagic):])
		return plain, true, err
	}
	return raw, false, nil
}
