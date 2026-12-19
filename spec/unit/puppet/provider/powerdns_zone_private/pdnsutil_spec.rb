# frozen_string_literal: true

require 'spec_helper'

provider_class = Puppet::Type.type(:powerdns_zone_private).provider(:pdnsutil)

describe provider_class do
  let(:resource) do
    Puppet::Type::Powerdns_zone_private.new(
      name: 'example.com',
      provider: described_class.name,
    )
  end

  let(:provider) { provider_class.new(resource) }

  it 'has its name set' do
    expect(resource[:name]).to eq('example.com')
  end

  { false => %w[create-zone load-zone], true => %w[create-zone load-zone rectify-zone] }.each do |rectify, commands|
    it "runs #{commands.join(', ')} with rectify => #{rectify}" do
      resource[:content] = ''
      resource[:rectify] = rectify
      calls = []
      allow(provider).to receive(:pdnsutil) { |_options, command| calls << command }
      provider.create
      expect(calls).to eq(commands)
    end
  end
end
