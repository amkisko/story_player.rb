# frozen_string_literal: true

%w[3.2 3.3 3.4 4.0].each do |version|
  appraise "ruby#{version.delete(".")}" do
    ruby "~> #{version}.0"

    group :test do
      if Gem::Version.new(version) >= Gem::Version.new("3.4")
        gem "polyrun", "~> 3.2.0", platforms: :ruby
      else
        remove_gem "polyrun"
      end
    end
  end
end
