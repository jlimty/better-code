package git

import "testing"

// Hidden checks for the better-code eval (GitHub CLI issue #8893). They are
// copied in after the agent's run and are never shown to it. Upstream's cases
// only cover ssh:// with [::1]; these cover git+ssh and longer IPv6 literals,
// check that ports are still stripped from ssh hosts that are not IPv6, and
// that hosts of other schemes are left as they were.

func TestEvalHiddenIPv6Hosts(t *testing.T) {
	for _, tt := range []struct{ url, scheme, host string }{
		{"git+ssh://git@[2001:db8::1]:2222/owner/repo.git", "ssh", "[2001:db8::1]"},
		{"ssh://git@[2001:db8::1]/owner/repo.git", "ssh", "[2001:db8::1]"},
		{"ssh://git@[::1]:22/tmp/git-repo", "ssh", "[::1]"},
		{"ssh://git@example.com:2222/owner/repo.git", "ssh", "example.com"},
		{"ssh://git@example.com/owner/repo.git", "ssh", "example.com"},
		{"https://[::1]:8443/owner/repo.git", "https", "[::1]:8443"},
		{"https://example.com:8443/owner/repo.git", "https", "example.com:8443"},
	} {
		u, err := ParseURL(tt.url)
		if err != nil {
			t.Errorf("%s: %v", tt.url, err)
			continue
		}
		if u.Scheme != tt.scheme || u.Host != tt.host {
			t.Errorf("%s: got scheme %q host %q, want %q %q", tt.url, u.Scheme, u.Host, tt.scheme, tt.host)
		}
	}
}
