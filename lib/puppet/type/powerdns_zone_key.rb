# frozen_string_literal: true

Puppet::Type.newtype(:powerdns_zone_key) do
  @doc = <<~DOC
    @summary Imports an existing DNSSEC key from a file into a zone.

    The key is identified by its key tag and its role. Keys of the zone that
    are not managed with Puppet are left alone. The zone is rectified after
    each change.

    The zone must exist. If it is managed with `powerdns_zone`, that resource
    is required automatically, as is the file resource of the key file.

    @example Sign a zone with existing keys
      powerdns_zone_key { 'example.org KSK':
        zone     => 'example.org',
        role     => 'ksk',
        key_file => '/etc/powerdns/keys/Kexample.org.+013+12345.private',
      }
  DOC

  ensurable do
    desc 'Whether the key should be present in the zone or absent.'
    defaultvalues
    defaultto :present
  end

  newparam(:name, namevar: true) do
    desc 'An arbitrary name for the resource.'
  end

  newparam(:zone) do
    desc 'The zone the key belongs to.'

    validate do |value|
      raise ArgumentError, 'zone needs to be a non-empty string' unless value.is_a?(String) && !value.empty?
    end

    munge { |value| value.downcase.chomp('.') }
  end

  newparam(:role) do
    desc 'The role of the key, `ksk` (flags 257) or `zsk` (flags 256).'
    newvalues(:ksk, :zsk)
    defaultto :ksk
  end

  newparam(:key_file) do
    desc "Path of the private key file in the format of BIND (`K<zone>.+<algorithm>+<key tag>.private`).
         Required if the key should be present."

    validate do |value|
      raise ArgumentError, 'key_file needs to be an absolute path' unless value.is_a?(String) && Puppet::Util.absolute_path?(value)
    end
  end

  newparam(:keytag) do
    desc 'The key tag (key id) of the key. Defaults to the key tag in the name of `key_file`, if it is named like BIND does it.'

    defaultto do
      match = %r{\+\d{3}\+(\d{5})\.private\z}.match(@resource[:key_file].to_s)
      match[1] if match
    end

    validate do |value|
      raise ArgumentError, 'keytag needs to be an integer between 0 and 65535' unless value.to_s.match?(%r{\A\d{1,5}\z}) && value.to_s.to_i <= 65_535
    end

    munge { |value| value.to_s.to_i }
  end

  newparam(:config_name) do
    desc "Virtual configuration name for the pdnsutil --config-name parameter, defaults to '' which will ignore the parameter."
    defaultto ''
  end

  newparam(:config_dir) do
    desc "Location directory of pdns.conf for the pdnsutil --config-dir parameter, defaults to '' which will take the system default."
    defaultto ''
  end

  newproperty(:active) do
    desc 'Whether the key is used for signing.'
    newvalues(:true, :false)
    defaultto :true
  end

  newproperty(:published) do
    desc 'Whether the key is published in the DNSKEY records of the zone.'
    newvalues(:true, :false)
    defaultto :true
  end

  validate do
    raise Puppet::Error, 'zone is required' if self[:zone].nil?
    raise Puppet::Error, 'key_file is required to import a key' if self[:ensure] == :present && self[:key_file].nil?
    raise Puppet::Error, 'keytag is required if it is not part of the name of key_file' if self[:keytag].nil?
  end

  autorequire(:file) do
    self[:key_file]
  end

  autorequire(:powerdns_zone) do
    self[:zone]
  end

  autorequire(:service) do
    ['pdns']
  end
end
