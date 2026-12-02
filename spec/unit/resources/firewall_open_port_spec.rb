require 'spec_helper'

# The guard strings here are the exact ones the resource builds. They were checked
# against real `ufw status` output (ufw 0.36.2, Ubuntu 24.04).
describe 'firewall_open_port' do
  step_into :firewall_open_port
  platform 'ubuntu', '24.04'

  before { stub_command('ufw status | grep -w "active"').and_return(true) }

  context 'from a source, on an interface' do
    recipe do
      firewall_open_port 'hairpin-443' do
        port 443
        protocol 'tcp'
        source '172.18.0.0/16'
        interface 'docker_gwbridge'
      end
    end

    guard = "ufw status | grep -E '^443/tcp on docker_gwbridge +ALLOW +172\\.18\\.0\\.0/16( |$)' >/dev/null"

    it 'adds the rule when ufw does not list it' do
      stub_command(guard).and_return(false)
      expect(chef_run).to run_execute('ufw-open-hairpin-443').with(
        command: 'ufw allow in on docker_gwbridge from 172.18.0.0/16 proto tcp to any port 443'
      )
    end

    it 'skips it when ufw already lists it, so converges stay quiet' do
      stub_command(guard).and_return(true)
      expect(chef_run).to_not run_execute('ufw-open-hairpin-443')
    end
  end

  context 'with no source and no interface' do
    recipe do
      firewall_open_port '2377' do
        port 2377
        protocol 'tcp'
      end
    end

    it 'guards on the global row only' do
      stub_command("ufw status | grep -E '^2377/tcp +ALLOW +Anywhere( |$)' >/dev/null").and_return(false)
      expect(chef_run).to run_execute('ufw-open-2377').with(command: 'ufw allow proto tcp to any port 2377')
    end
  end

  context 'with an interface on firewalld' do
    platform 'centos', '8'

    recipe do
      firewall_open_port '443' do
        port 443
        protocol 'tcp'
        interface 'eth0'
      end
    end

    it 'fails instead of opening the port on every interface' do
      expect { chef_run }.to raise_error(/interface is ufw-only/)
    end
  end
end
