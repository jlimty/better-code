// Upstream's test for go-zero issue #1969, from the fix's pull request
// (core/mapping/unmarshaler_test.go). Renamed with an Eval prefix so it cannot
// clash with a test the agent wrote. Copyright (c) 2022 zeromicro, MIT License:
// see LICENSE-go-zero next to this file. https://github.com/zeromicro/go-zero

package mapping

import (
	"encoding/json"
	"testing"

	"github.com/stretchr/testify/assert"
)

func TestEvalUpstreamUnmarshalWithJsonNumberOptionsIncorrect(t *testing.T) {
	type inner struct {
		Value     string `key:"value,options=first|second"`
		Incorrect int    `key:"incorrect,options=1|2"`
	}
	m := map[string]interface{}{
		"value":     "first",
		"incorrect": json.Number("3"),
	}

	var in inner
	assert.NotNil(t, UnmarshalKey(m, &in))
}
