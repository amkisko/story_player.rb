.DEFAULT_GOAL := check
.PHONY: check setup browser-install appraisals lint trunk-fmt trunk-check test test-rspec test-polyrun package release pray-install pray-verify audit

check: lint test package

release:
	ruby usr/bin/release.rb

setup:
	bundle install
	$(MAKE) browser-install

browser-install:
	npm install --no-package-lock --no-save playwright@1.65.1
	node_modules/.bin/playwright install $(PLAYWRIGHT_INSTALL_FLAGS) chromium

appraisals:
	bundle exec appraisal generate

lint:
	bundle exec rubocop

trunk-fmt:
	trunk fmt

trunk-check:
	trunk check

test:
	@if bundle info polyrun >/dev/null 2>&1; then \
		$(MAKE) test-polyrun; \
	else \
		$(MAKE) test-rspec; \
	fi

test-rspec:
	bundle exec rspec spec

test-polyrun:
	bundle exec polyrun parallel-rspec --merge-failures

package:
	ruby usr/scripts/check-package.rb

pray-install:
	bundle exec pray install

pray-verify:
	bundle exec pray verify --strict

audit:
	bundle exec bundle-audit update
	@status=0; for lockfile in Gemfile.lock gemfiles/*.gemfile.lock; do \
		printf '\n%s\n' "$$lockfile"; \
		bundle exec bundle-audit check --no-update --gemfile-lock "$$lockfile" || status=1; \
	done; exit $$status
