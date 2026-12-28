TEST_IMAGE := agent-foundry-test

.PHONY: check lint test

check: lint test

lint:
	test/lint

# Runs the tests under bash 3.2 in Docker. On macOS, `bats test` also works.
test:
	docker build -q -t $(TEST_IMAGE) test >/dev/null
	docker run --rm -v "$(CURDIR):/src:ro" -w /src -e AF_EXPECT_BASH=3.2 $(TEST_IMAGE) bats test
