# frozen_string_literal: true

Puppet::Type.type(:powerdns_zone_key).provide(:pdnsutil) do
  desc 'Manages the DNSSEC keys of a zone using the pdnsutil command.'

  commands pdnsutil: 'pdnsutil'

  def pdnsutil_options
    options = []
    options.push('--config-dir', resource[:config_dir]) unless resource[:config_dir].to_s.empty?
    options.push('--config-name', resource[:config_name]) unless resource[:config_name].to_s.empty?
    options
  end

  def key
    @key ||= find_key || {}
  end

  # The flags are compared instead of the printed role, because PowerDNS calls
  # a key CSK as long as it is the only one of its zone.
  def find_key
    flags = { ksk: 257, zsk: 256 }[resource[:role]]
    zone_info.each_line do |line|
      match = line.match(%r{^ID = (?<id>\d+) \(\w+\), flags = (?<flags>\d+), tag = (?<tag>\d+),.*\s(?<active>Active|Inactive)\s+(?<published>Published|Unpublished)\b})
      next unless match && match[:tag].to_i == resource[:keytag] && match[:flags].to_i == flags

      return {
        id: match[:id],
        active: (match[:active] == 'Active') ? :true : :false,
        published: (match[:published] == 'Published') ? :true : :false,
      }
    end
    nil
  end

  def zone_info
    pdnsutil(pdnsutil_options, 'show-zone', resource[:zone])
  rescue Puppet::ExecutionFailure => e
    # The zone doesn't exist yet, e.g. in noop mode
    debug("Could not read the keys of zone #{resource[:zone]}: #{e.message}")
    ''
  end

  def exists?
    !key.empty?
  end

  def key_ids
    zone_info.scan(%r{^ID = (\d+)}).flatten
  end

  def create
    existing_ids = key_ids
    pdnsutil(
      pdnsutil_options, 'import-zone-key', resource[:zone], resource[:key_file], resource[:role].to_s,
      (resource[:active] == :true) ? 'active' : 'inactive',
      (resource[:published] == :true) ? 'published' : 'unpublished'
    )
    @key = nil
    @changed = true
    return if exists?

    # Don't leave an unexpected key behind, it would be imported on every run
    (key_ids - existing_ids).each { |id| pdnsutil(pdnsutil_options, 'remove-zone-key', resource[:zone], id) }
    raise Puppet::Error, "#{resource[:key_file]} is not a #{resource[:role]} with key tag #{resource[:keytag]}"
  end

  def destroy
    pdnsutil(pdnsutil_options, 'remove-zone-key', resource[:zone], key[:id])
    @key = nil
    @changed = true
  end

  def active
    key[:active]
  end

  def active=(value)
    pdnsutil(pdnsutil_options, (value == :true) ? 'activate-zone-key' : 'deactivate-zone-key', resource[:zone], key[:id])
    @changed = true
  end

  def published
    key[:published]
  end

  def published=(value)
    pdnsutil(pdnsutil_options, (value == :true) ? 'publish-zone-key' : 'unpublish-zone-key', resource[:zone], key[:id])
    @changed = true
  end

  # Whether a zone is signed changes the DNSSEC fields of its records
  def flush
    return unless @changed

    pdnsutil(pdnsutil_options, 'rectify-zone', resource[:zone])
    @changed = false
  end
end
