# Repo gates: the sync tests, then drift between shared/ and the skills.
.PHONY: check sync

check:
	sh scripts/test-sync-shared.sh
	sh scripts/sync-shared.sh --check

sync:
	sh scripts/sync-shared.sh
