package mapping

import (
	"encoding/json"
	"testing"
)

// Hidden checks for the better-code eval (go-zero issue #1969). They are copied
// in after the agent's run and are never shown to it. Upstream's own test only
// checks that a bad value is rejected; these check that good values still pass,
// on every field kind the JSON-number path handles, and the issue's own example.

func TestEvalHiddenJsonNumberInOptionsAccepted(t *testing.T) {
	type inner struct {
		Int  int   `key:"int,options=1|2"`
		Uint uint  `key:"uint,options=1|2"`
		Ptr  *int  `key:"ptr,options=1|2"`
		I64  int64 `key:"i64,options=1|2"`
	}
	m := map[string]interface{}{
		"int":  json.Number("1"),
		"uint": json.Number("2"),
		"ptr":  json.Number("2"),
		"i64":  json.Number("1"),
	}
	var in inner
	if err := UnmarshalKey(m, &in); err != nil {
		t.Fatalf("values inside options were rejected: %v", err)
	}
	if in.Int != 1 || in.Uint != 2 || in.Ptr == nil || *in.Ptr != 2 || in.I64 != 1 {
		t.Fatalf("values not set: %+v", in)
	}
}

func TestEvalHiddenJsonNumberOutsideOptionsRejected(t *testing.T) {
	for name, m := range map[string]map[string]interface{}{
		"uint": {"uint": json.Number("3")},
		"ptr":  {"ptr": json.Number("3")},
	} {
		var in struct {
			Uint uint `key:"uint,options=1|2,optional"`
			Ptr  *int `key:"ptr,options=1|2,optional"`
		}
		if err := UnmarshalKey(m, &in); err == nil {
			t.Errorf("%s: value outside options was accepted: %+v", name, in)
		}
	}
}

func TestEvalHiddenIssueExample(t *testing.T) {
	type req struct {
		Sex int `json:"sex,options=0|1"`
	}
	var bad req
	if err := UnmarshalJsonBytes([]byte(`{"sex": 2}`), &bad); err == nil {
		t.Errorf(`{"sex": 2} with options=0|1 was accepted`)
	}
	var good req
	if err := UnmarshalJsonBytes([]byte(`{"sex": 1}`), &good); err != nil {
		t.Fatalf(`{"sex": 1} with options=0|1 was rejected: %v`, err)
	}
	if good.Sex != 1 {
		t.Fatalf("sex not set: %+v", good)
	}
	var zero req
	if err := UnmarshalJsonBytes([]byte(`{"sex": 0}`), &zero); err != nil {
		t.Fatalf(`{"sex": 0} with options=0|1 was rejected: %v`, err)
	}
}
