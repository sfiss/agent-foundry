TEST_IMAGE := agent-foundry-test
LINUX_TEST_IMAGE := agent-foundry-test-linux

.PHONY: check lint test typecheck

# The kit's Node image.
NODE_IMAGE := docker.io/library/node:24.24.0-trixie-slim@sha256:fc3d17e5f2086c620cceb5410af6a7b1e44e6e3079865fbd991101784c896fe6

check: lint typecheck test

lint:
	test/lint
	test/doc-links

# Checks the Paseo plugin against its pinned SDK and runs the login tests in a copy.
typecheck:
	docker run --rm -u "$$(id -u)" -e HOME=/tmp -v "$(CURDIR)/paseo-plugin:/src:ro" $(NODE_IMAGE) \
		sh -c 'cp -r /src /tmp/plugin && cd /tmp/plugin && npm ci --ignore-scripts --no-fund --no-audit --no-update-notifier --loglevel=error >/dev/null && npm run --silent typecheck && npm test --silent'

# Runs the tests under bash 3.2, then on Debian with a real Secret Service, in Docker.
# On macOS, `bats test` also works.
test:
	docker build -q -t $(TEST_IMAGE) test >/dev/null
	# A symlinked TMPDIR, like macOS's /var -> /private/var.
	docker run --rm -v "$(CURDIR):/src:ro" -w /src -e AF_EXPECT_BASH=3.2 $(TEST_IMAGE) \
		sh -c 'mkdir /tmp/real && ln -s /tmp/real /tmp/link && TMPDIR=/tmp/link exec bats test'
	docker build -q -t $(LINUX_TEST_IMAGE) -f test/linux.Dockerfile test >/dev/null
	docker run --rm --init -v "$(CURDIR):/src:ro" -w /src -e AF_REAL_SECRET_SERVICE=1 $(LINUX_TEST_IMAGE) with-keyring bats test
