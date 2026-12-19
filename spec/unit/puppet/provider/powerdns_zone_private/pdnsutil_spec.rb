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

  ['', '.'].each do |dot|
    it "reads a zone with owner names ending in '#{dot}'" do
      allow(provider).to receive(:pdnsutil).and_return(
        "$ORIGIN .\nexample.com#{dot}\t3600\tIN\tSOA\tns1.example.com. root.example.com. 42 1 2 3 4\nexample.com#{dot}\t3600\tIN\tNS\tns1.example.com.\n",
      )
      expect(provider.content).to eq(
        "$ORIGIN .\nexample.com\t3600\tIN\tNS\tns1.example.com.\nexample.com\t3600\tIN\tSOA\tns1.example.com. root.example.com. _SERIAL_ 1 2 3 4\n",
      )
    end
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
