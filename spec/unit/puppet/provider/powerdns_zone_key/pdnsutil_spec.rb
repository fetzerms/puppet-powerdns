# frozen_string_literal: true

require 'spec_helper'

describe Puppet::Type.type(:powerdns_zone_key).provider(:pdnsutil) do
  let(:params) { {} }
  let(:provider) do
    described_class.new(
      Puppet::Type::Powerdns_zone_key.new({ name: 'key', zone: 'example.com', key_file: key_file, provider: described_class.name }.merge(params)),
    )
  end
  let(:zone_info) { [header] }
  let(:calls) { [] }

  def key_file
    '/etc/powerdns/keys/Kexample.com.+008+08356.private'
  end

  def header
    "This is a Native zone\nZone has NSEC semantics\nkeys: \n"
  end

  def ksk
    "ID = 3 (KSK), flags = 257, tag = 8356, algo = 8, bits = 4096\t  Active\t Published  ( RSASHA256 ) \n"
  end

  def zsk
    "ID = 4 (ZSK), flags = 256, tag = 20118, algo = 8, bits = 2048\tInactive\t Unpublished  ( RSASHA256 ) \n"
  end

  before do
    # The last output is repeated
    allow(provider).to receive(:pdnsutil) do |_options, command, *args|
      if command == 'show-zone'
        (zone_info.length > 1) ? zone_info.shift : zone_info.first
      else
        calls << [command, *args]
        ''
      end
    end
  end

  context 'when the key is missing' do
    let(:zone_info) { [header + zsk, header + zsk, header + zsk + ksk] }

    it 'imports the key and rectifies the zone' do
      expect(provider.exists?).to be(false)
      provider.create
      provider.flush
      expect(calls).to eq(
        [
          ['import-zone-key', 'example.com', key_file, 'ksk', 'active', 'published'],
          ['rectify-zone', 'example.com'],
        ],
      )
    end
  end

  context 'when the file contains another key' do
    let(:params) { { keytag: 42 } }
    let(:zone_info) { [header + zsk, header + zsk + ksk] }

    it 'removes that key again and fails' do
      expect { provider.create }.to raise_error(Puppet::Error, %r{is not a ksk with key tag 42})
      expect(calls.last).to eq(['remove-zone-key', 'example.com', '3'])
    end
  end

  context 'when a key has the same tag but another role' do
    let(:params) { { role: :zsk } }
    let(:zone_info) { [header + ksk] }

    it 'does not match' do
      expect(provider.exists?).to be(false)
    end
  end

  context 'when the key exists' do
    let(:zone_info) { [header + zsk + ksk] }

    it 'reads its state and changes nothing' do
      expect(provider.exists?).to be(true)
      expect(provider.active).to eq(:true)
      expect(provider.published).to eq(:true)
      provider.flush
      expect(calls).to be_empty
    end

    it 'can deactivate, unpublish and remove it' do
      provider.active = :false
      provider.published = :false
      provider.destroy
      provider.flush
      expect(calls).to eq(
        [
          ['deactivate-zone-key', 'example.com', '3'],
          ['unpublish-zone-key', 'example.com', '3'],
          ['remove-zone-key', 'example.com', '3'],
          ['rectify-zone', 'example.com'],
        ],
      )
    end
  end

  context 'when the key is inactive and unpublished' do
    let(:params) { { role: :zsk, keytag: 20_118 } }
    let(:zone_info) { [header + zsk + ksk] }

    it 'can activate and publish it' do
      expect(provider.active).to eq(:false)
      expect(provider.published).to eq(:false)
      provider.active = :true
      provider.published = :true
      expect(calls).to eq([['activate-zone-key', 'example.com', '4'], ['publish-zone-key', 'example.com', '4']])
    end
  end

  context 'when the zone does not exist' do
    it 'reports the key as missing' do
      allow(provider).to receive(:pdnsutil).and_raise(Puppet::ExecutionFailure, "Zone 'example.com' not found!")
      expect(provider.exists?).to be(false)
    end
  end
end
