# frozen_string_literal: true

require "story_player"

RSpec.describe StoryPlayer::Bridge do
  it "accepts browser messages only from active, trusted top-level pages" do
    page = double("browser page", url: "https://rails.fi/test", closed?: false)
    allow(page).to receive(:expose_binding) { |_name, callback|
      @callback = callback
      nil
    }
    allow(page).to receive(:add_init_script)
    allow(page).to receive(:evaluate)
    handled = []
    bridge = described_class.new(page, allowed_origins: ["https://CHECKOUT.rails.fi:443"])
    bridge.start("", cleanup: "") { |location, operation|
      handled << [location.origin, operation]
      true
    }

    frame = Struct.new(:url, :parent_frame)
    main = frame.new("https://rails.fi/test")
    checkout = frame.new("https://checkout.rails.fi/review")
    expect(@callback.call({frame: main}, "state")).to be(true)
    expect(@callback.call({frame: checkout}, "state")).to be(true)
    expect(@callback.call({frame: frame.new("https://other.rails.fi/test")}, "state")).to be(false)
    expect(@callback.call({frame: frame.new(main.url, main)}, "state")).to be(false)

    bridge.close
    expect(@callback.call({frame: main}, "state")).to be(false)
    expect(handled).to eq([["https://rails.fi", "state"], ["https://checkout.rails.fi", "state"]])
  end
end
