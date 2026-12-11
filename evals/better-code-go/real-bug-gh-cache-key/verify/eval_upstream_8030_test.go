// Upstream's test case for GitHub CLI issue #8030, from the fix's pull request
// (one case added to TestDeleteRun in pkg/cmd/cache/delete/delete_test.go, run
// the way that test runs its cases). Renamed with an Eval prefix so it cannot
// clash with a test the agent wrote. Copyright (c) 2019 GitHub Inc., MIT
// License: see LICENSE-cli next to this file. https://github.com/cli/cli

package delete

import (
	"net/http"
	"net/url"
	"testing"

	"github.com/cli/cli/v2/internal/ghrepo"
	"github.com/cli/cli/v2/pkg/httpmock"
	"github.com/cli/cli/v2/pkg/iostreams"
	"github.com/stretchr/testify/assert"
)

func TestEvalUpstreamDeleteRunPercentEncodesKey(t *testing.T) {
	reg := &httpmock.Registry{}
	reg.Register(
		httpmock.QueryMatcher("DELETE", "repos/OWNER/REPO/actions/caches", url.Values{
			"key": []string{"a weird＿cache+key"},
		}),
		httpmock.StatusStringResponse(204, ""),
	)
	opts := DeleteOptions{Identifier: "a weird＿cache+key"}
	opts.HttpClient = func() (*http.Client, error) {
		return &http.Client{Transport: reg}, nil
	}
	ios, _, stdout, stderr := iostreams.Test()
	ios.SetStdoutTTY(true)
	ios.SetStdinTTY(true)
	ios.SetStderrTTY(true)
	opts.IO = ios
	opts.BaseRepo = func() (ghrepo.Interface, error) {
		return ghrepo.New("OWNER", "REPO"), nil
	}
	defer reg.Verify(t)

	err := deleteRun(&opts)
	assert.NoError(t, err)
	assert.Equal(t, "✓ Deleted 1 cache from OWNER/REPO\n", stdout.String())
	assert.Equal(t, "", stderr.String())
}
