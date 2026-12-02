# This resource would open a firewall port
unified_mode true

provides :firewall_open_port,
          os: 'linux'

property :port,
          Integer,
          description: 'Specify the port to open'

property :protocol,
          String,
          description: 'Specify the protocol to open'

property :comment,
          String,
          default: '',
          description: 'Comment to add on UFW'

property :source,
          String,
          default: '',
          description: 'UFW allow from IP or IP range'

property :interface,
          String,
          default: '',
          regex: /\A[\w.-]*\z/,
          description: 'UFW only: allow only traffic arriving on this interface, e.g. docker_gwbridge'

property :zone,
          String,
          default: '',
          description: 'Firewalld allow from specific zone. The Zone must exist'

action_class do
  def firewalld?
    platform?('oracle', 'centos', 'fedora')
  end

  # Ignoring it would open the port on every interface, wider than asked for.
  def refuse_interface_on_firewalld
    return if new_resource.interface.empty?
    raise "firewall_open_port[#{new_resource.name}]: interface is ufw-only; on firewalld put the interface in a zone and set zone"
  end

  def zone_arg
    new_resource.zone.empty? ? '' : "--zone=#{new_resource.zone} "
  end

  # flag is --add-port or --remove-port
  def firewalld_cmd(flag)
    "firewall-cmd #{flag}=#{new_resource.port}/#{new_resource.protocol} #{zone_arg}--permanent && firewall-cmd --reload"
  end

  def firewalld_listed
    "firewall-cmd --list-ports #{zone_arg}| grep -w #{new_resource.port}/#{new_resource.protocol}"
  end

  # The same spec adds the rule ("ufw <spec>") and deletes it ("ufw delete <spec>").
  def ufw_spec
    spec = +'allow '
    spec << "in on #{new_resource.interface} " unless new_resource.interface.empty?
    spec << "from #{new_resource.source} " unless new_resource.source.to_s.empty?
    spec << "proto #{new_resource.protocol} to any port #{new_resource.port}"
  end

  # ufw status lists this rule as one row, "<port>/<proto>[ on <iface>]  ALLOW  <source|Anywhere>"
  # (plus "# comment" if any). Match the whole row, so a rule for another port, source or
  # interface doesn't count as this one. A miss is harmless: ufw skips rules it already has.
  def ufw_listed
    rule = "#{new_resource.port}/#{new_resource.protocol}"
    to = new_resource.interface.empty? ? rule : "#{rule} on #{new_resource.interface}"
    from = new_resource.source.to_s.empty? ? 'Anywhere' : new_resource.source.to_s
    esc = ->(s) { s.gsub('.') { '\.' } }
    "ufw status | grep -E '^#{esc.call(to)} +ALLOW +#{esc.call(from)}( |$)' >/dev/null"
  end
end

action :create do
  if firewalld?
    refuse_interface_on_firewalld

    # Check if firewall is up and running
    log 'firewall_unconfigured' do
      level        :fatal
      message      'Cannot open ports as the firewall service is not running'
      not_if       'systemctl status firewalld | grep "active (running)"'
    end

    execute "firewalld-open-#{new_resource.name}" do
      command firewalld_cmd('--add-port')
      only_if 'systemctl status firewalld | grep "active (running)"'
      not_if firewalld_listed
    end

  elsif platform?('ubuntu')
    # Check if firewall is up and running
    log 'firewall_unconfigured' do
      level        :fatal
      message      'Cannot open ports as the firewall service is not running'
      not_if       'ufw status | grep -w "active"'
    end

    execute "ufw-open-#{new_resource.name}" do
      command "ufw #{ufw_spec}"
      not_if ufw_listed
    end
  end
end

# Removes the rule that :create with the same properties adds. Other rules for the
# same port (another source or interface) stay.
action :delete do
  if firewalld?
    refuse_interface_on_firewalld

    execute "firewalld-close-#{new_resource.name}" do
      command firewalld_cmd('--remove-port')
      only_if firewalld_listed
    end

  elsif platform?('ubuntu')
    execute "ufw-close-#{new_resource.name}" do
      command "ufw delete #{ufw_spec}"
      only_if ufw_listed
    end
  end
end
