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

action :create do
  case node['platform']
  when 'oracle', 'centos', 'fedora'
    # Ignoring it would open the port on every interface, wider than asked for.
    unless new_resource.interface.empty?
      raise "firewall_open_port[#{new_resource.name}]: interface is ufw-only; on firewalld put the interface in a zone and set zone"
    end

    # Check if firewall is up and running
    log 'firewall_unconfigured' do
      level        :fatal
      message      'Cannot open ports as the firewall service is not running'
      not_if       'systemctl status firewalld | grep "active (running)"'
    end

    cmd = "firewall-cmd --add-port=#{new_resource.port}/#{new_resource.protocol} "
    check = 'firewall-cmd --list-ports '

    if new_resource.zone != ''
      cmd.concat("--zone=#{new_resource.zone} ")
      check.concat("--zone=#{new_resource.zone} ")
    end

    cmd.concat('--permanent ')
    cmd.concat('&& firewall-cmd --reload')
    check.concat("| grep -w #{new_resource.port}/#{new_resource.protocol}")

    execute "firewalld-open-#{new_resource.name}" do
      command cmd
      only_if 'systemctl status firewalld | grep "active (running)"'
      not_if check
    end

  when 'ubuntu'
    # Check if firewall is up and running
    log 'firewall_unconfigured' do
      level        :fatal
      message      'Cannot open ports as the firewall service is not running'
      not_if       'ufw status | grep -w "active"'
    end

    src = new_resource.source.to_s
    iface = new_resource.interface
    rule = "#{new_resource.port}/#{new_resource.protocol}"

    cmd = 'ufw allow '
    cmd.concat("in on #{iface} ") unless iface.empty?
    cmd.concat("from #{src} ") unless src.empty?
    cmd.concat("proto #{new_resource.protocol} to any port #{new_resource.port}")

    # ufw status lists this rule as one row, "<port>/<proto>[ on <iface>]  ALLOW  <source|Anywhere>"
    # (plus "# comment" if any). Match the whole row, so a rule for another port, source or
    # interface doesn't count as this one. A miss is harmless: ufw skips rules it already has.
    to = iface.empty? ? rule : "#{rule} on #{iface}"
    from = src.empty? ? 'Anywhere' : src
    esc = ->(s) { s.gsub('.') { '\.' } }
    check = "ufw status | grep -E '^#{esc.call(to)} +ALLOW +#{esc.call(from)}( |$)' >/dev/null"

    execute "ufw-open-#{new_resource.name}" do
      command cmd
      not_if check
    end

  end
end
