# frozen_string_literal: true

require 'spec_helper'

describe Puppet::Type.type(:powerdns_zone_key) do
  let(:key_file) { '/etc/powerdns/keys/Kexample.com.+008+08356.private' }
  let(:params) { { name: 'ksk', zone: 'example.com', key_file: key_file } }
  let(:key) { described_class.new(params) }

  it 'has defaults' do
    expect(key[:ensure]).to eq(:present)
    expect(key[:role]).to eq(:ksk)
    expect(key[:active]).to eq(:true)
    expect(key[:published]).to eq(:true)
    expect(key[:config_dir]).to eq('')
    expect(key[:config_name]).to eq('')
  end

  it 'takes the key tag from the file name' do
    expect(key[:keytag]).to eq(8356)
  end

  it 'prefers an explicit key tag' do
    expect(described_class.new(params.merge(keytag: 42))[:keytag]).to eq(42)
  end

  it 'normalizes the zone name' do
    expect(described_class.new(params.merge(zone: 'Example.COM.'))[:zone]).to eq('example.com')
  end

  it 'requires a zone' do
    expect { described_class.new(name: 'ksk', key_file: key_file) }.to raise_error(Puppet::Error, %r{zone is required})
  end

  it 'requires a key file for present keys' do
    expect { described_class.new(name: 'ksk', zone: 'example.com', keytag: 42) }.to raise_error(Puppet::Error, %r{key_file is required})
  end

  it 'does not require a key file for absent keys' do
    expect(described_class.new(name: 'ksk', zone: 'example.com', keytag: 42, ensure: :absent)[:ensure]).to eq(:absent)
  end

  it 'requires a key tag if the file name has none' do
    expect { described_class.new(params.merge(key_file: '/tmp/key')) }.to raise_error(Puppet::Error, %r{keytag is required})
  end

  it 'rejects invalid key tags' do
    expect { described_class.new(params.merge(keytag: 65_536)) }.to raise_error(Puppet::Error, %r{keytag needs to be})
  end

  it 'rejects invalid roles' do
    expect { described_class.new(params.merge(role: 'csk')) }.to raise_error(Puppet::Error, %r{Invalid value "csk"})
  end

  it 'autorequires the key file, the zone and the service' do
    catalog = Puppet::Resource::Catalog.new
    required = [
      Puppet::Type.type(:file).new(name: key_file),
      Puppet::Type.type(:powerdns_zone).new(name: 'example.com'),
      Puppet::Type.type(:service).new(name: 'pdns'),
    ]
    catalog.add_resource(key, *required)

    expect(key.autorequire.map { |edge| edge.source.ref }).to match_array(required.map(&:ref))
  end
end
