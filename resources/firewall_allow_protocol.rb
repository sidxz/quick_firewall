# This resource allows an IP protocol that has no ports, e.g. esp, ah or gre
unified_mode true

provides :firewall_allow_protocol,
          os: 'linux'

property :protocol,
          String,
          name_property: true,
          regex: /\A[a-z0-9]+\z/,
          description: 'IP protocol to allow, e.g. esp, ah, gre'

property :source,
          String,
          default: '',
          regex: %r{\A([0-9a-fA-F:.]+(/[0-9]{1,3})?)?\z},
          description: 'Allow only from this IP or subnet; empty allows from anywhere'

property :comment,
          String,
          default: '',
          regex: /\A[\w .,:-]*\z/,
          description: 'Comment to add on UFW'

property :zone,
          String,
          default: '',
          regex: /\A[\w-]*\z/,
          description: 'Firewalld zone to add the rule to. The Zone must exist'

action :create do
  proto = new_resource.protocol
  src = new_resource.source

  case node['platform']
  when 'oracle', 'centos', 'fedora'

    log 'firewall_unconfigured' do
      level        :fatal
      message      'Cannot allow protocols as the firewall service is not running'
      not_if       'systemctl status firewalld | grep "active (running)"'
    end

    zone = new_resource.zone == '' ? '' : "--zone=#{new_resource.zone} "
    if src == ''
      cmd = "firewall-cmd #{zone}--add-protocol=#{proto} --permanent && firewall-cmd --reload"
      check = "firewall-cmd #{zone}--list-protocols | grep -w #{proto}"
    else
      family = src.include?(':') ? 'ipv6' : 'ipv4'
      rule = "rule family=\"#{family}\" source address=\"#{src}\" protocol value=\"#{proto}\" accept"
      cmd = "firewall-cmd #{zone}--add-rich-rule='#{rule}' --permanent && firewall-cmd --reload"
      check = "firewall-cmd #{zone}--list-rich-rules | grep -wF '#{src}' | grep -w #{proto}"
    end

    execute "firewalld-allow-#{new_resource.name}" do
      command cmd
      only_if 'systemctl status firewalld | grep "active (running)"'
      not_if check
    end

  when 'ubuntu'
    log 'firewall_unconfigured' do
      level        :fatal
      message      'Cannot allow protocols as the firewall service is not running'
      not_if       'ufw status | grep -w "active"'
    end

    from = src == '' ? 'any' : src
    cmd = "ufw allow proto #{proto} from #{from} to any"
    cmd.concat(" comment '#{new_resource.comment}'") if new_resource.comment != ''
    # ufw status shows these rules as e.g. "Anywhere/esp  ALLOW  10.0.0.5/esp".
    # If the guard misses, ufw itself skips an existing rule, so a rerun is harmless.
    check = "ufw status | grep -w ALLOW | grep -w '#{proto}' | grep -wF '#{src == '' ? 'Anywhere' : src}'"

    execute "ufw-allow-#{new_resource.name}" do
      command cmd
      not_if check
    end

  end
end
