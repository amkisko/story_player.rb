# frozen_string_literal: true

source "https://rubygems.org"
gemspec

group :development do
  gem "appraisal", "~> 2.5"
  gem "bundler-audit", "~> 0.9.3", require: false
  gem "pray-cli", "~> 1.27.1", require: false
end

group :test do
  gem "capybara-playwright-driver", "~> 0.5.15"
  gem "minitest", ">= 5"
  gem "playwright-ruby-client", "1.65.1"
  gem "rspec", "~> 3.13"
  gem "polyrun", "~> 3.2.0", platforms: :ruby if Gem::Version.new(RUBY_VERSION) >= Gem::Version.new("3.4")
end
