package delete

import (
	"net/http"
	"net/url"
	"testing"

	"github.com/cli/cli/v2/internal/ghrepo"
	"github.com/cli/cli/v2/pkg/httpmock"
	"github.com/cli/cli/v2/pkg/iostreams"
)

// Hidden checks for the better-code eval (GitHub CLI issue #8030). They are
// copied in after the agent's run and are never shown to it. Upstream's case
// only uses a space, `+` and `＿`, so a fix that escapes just those passes it.
// These send keys with every character that has a meaning in a query string,
// and a key that is already percent-encoded text, and require the server to
// see exactly the key the user typed as the only query parameter.

func TestEvalHiddenDeleteKeysReachServerExactly(t *testing.T) {
	for _, key := range []string{
		"a&b=c",
		"100%",
		"x#y?z",
		"a%2Bb",
		"key;with;semicolons",
		"ünïcödé key+1",
	} {
		t.Run(key, func(t *testing.T) {
			var got url.Values
			reg := &httpmock.Registry{}
			reg.Register(
				func(req *http.Request) bool {
					if req.Method != "DELETE" || req.URL.Path != "/repos/OWNER/REPO/actions/caches" {
						return false
					}
					got = req.URL.Query()
					return true
				},
				httpmock.StatusStringResponse(204, ""),
			)
			ios, _, _, _ := iostreams.Test()
			opts := DeleteOptions{
				Identifier: key,
				IO:         ios,
				HttpClient: func() (*http.Client, error) { return &http.Client{Transport: reg}, nil },
				BaseRepo:   func() (ghrepo.Interface, error) { return ghrepo.New("OWNER", "REPO"), nil },
			}
			if err := deleteRun(&opts); err != nil {
				t.Fatalf("delete %q: %v", key, err)
			}
			if len(got) != 1 || len(got["key"]) != 1 || got.Get("key") != key {
				t.Fatalf("delete %q: server saw query %v", key, got)
			}
		})
	}
}

func TestEvalHiddenDeleteByIDStillUsesPath(t *testing.T) {
	reg := &httpmock.Registry{}
	reg.Register(httpmock.REST("DELETE", "repos/OWNER/REPO/actions/caches/123"), httpmock.StatusStringResponse(204, ""))
	ios, _, _, _ := iostreams.Test()
	opts := DeleteOptions{
		Identifier: "123",
		IO:         ios,
		HttpClient: func() (*http.Client, error) { return &http.Client{Transport: reg}, nil },
		BaseRepo:   func() (ghrepo.Interface, error) { return ghrepo.New("OWNER", "REPO"), nil },
	}
	defer reg.Verify(t)
	if err := deleteRun(&opts); err != nil {
		t.Fatal(err)
	}
}
