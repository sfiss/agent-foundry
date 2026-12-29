TEST_IMAGE := agent-foundry-test
LINUX_TEST_IMAGE := agent-foundry-test-linux

.PHONY: check lint test

check: lint test

lint:
	test/lint
	test/doc-links

# Runs the tests under bash 3.2, then on Debian with a real Secret Service, in Docker.
# On macOS, `bats test` also works.
test:
	docker build -q -t $(TEST_IMAGE) test >/dev/null
	# A symlinked TMPDIR, like macOS's /var -> /private/var.
	docker run --rm -v "$(CURDIR):/src:ro" -w /src -e AF_EXPECT_BASH=3.2 $(TEST_IMAGE) \
		sh -c 'mkdir /tmp/real && ln -s /tmp/real /tmp/link && TMPDIR=/tmp/link exec bats test'
	docker build -q -t $(LINUX_TEST_IMAGE) -f test/linux.Dockerfile test >/dev/null
	docker run --rm --init -v "$(CURDIR):/src:ro" -w /src -e AF_REAL_SECRET_SERVICE=1 $(LINUX_TEST_IMAGE) with-keyring bats test
