// Upstream's test cases for GitHub CLI issue #8893, from the fix's pull request
// (two cases added to TestParseURL in git/url_test.go, with its checks).
// Renamed with an Eval prefix so it cannot clash with a test the agent wrote.
// Copyright (c) 2019 GitHub Inc., MIT License: see LICENSE-cli next to this
// file. https://github.com/cli/cli

package git

import "testing"

func TestEvalUpstreamParseURLIPv6(t *testing.T) {
	type url struct {
		Scheme string
		User   string
		Host   string
		Path   string
	}
	tests := []struct {
		name string
		url  string
		want url
	}{
		{
			name: "ssh, ipv6",
			url:  "ssh://git@[::1]/owner/repo.git",
			want: url{Scheme: "ssh", User: "git", Host: "[::1]", Path: "/owner/repo.git"},
		},
		{
			name: "ssh with port, ipv6",
			url:  "ssh://git@[::1]:22/owner/repo.git",
			want: url{Scheme: "ssh", User: "git", Host: "[::1]", Path: "/owner/repo.git"},
		},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			u, err := ParseURL(tt.url)
			if err != nil {
				t.Fatalf("got error: %v", err)
			}
			if u.Scheme != tt.want.Scheme {
				t.Errorf("expected scheme %q, got %q", tt.want.Scheme, u.Scheme)
			}
			if u.User.Username() != tt.want.User {
				t.Errorf("expected user %q, got %q", tt.want.User, u.User.Username())
			}
			if u.Host != tt.want.Host {
				t.Errorf("expected host %q, got %q", tt.want.Host, u.Host)
			}
			if u.Path != tt.want.Path {
				t.Errorf("expected path %q, got %q", tt.want.Path, u.Path)
			}
		})
	}
}
