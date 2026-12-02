# quick_firewall CHANGELOG

This file is used to list changes made in each version of the quick_firewall cookbook.

## 0.1.6

- `firewall_open_port`: fix the ufw guard, which was missing a `|` before `grep -w 'ALLOW'` and so never matched. The rule was re-applied, and reported as updated, on every Chef run. The guard now matches the whole `ufw status` row (port/protocol, interface, source), so a rule for another port, source or interface no longer counts as this one.
- `firewall_open_port`: new `interface` property (ufw only) that allows traffic arriving on one interface, e.g. `docker_gwbridge`. Setting it on firewalld fails the run instead of opening the port on every interface.
- First ChefSpec specs (`spec/unit/resources/firewall_open_port_spec.rb`).

## 0.1.5

- New resource `firewall_allow_protocol` to allow IP protocols that have no ports (esp, ah, gre), optionally from one source, on ufw and firewalld.

## 0.1.0

Initial release.

- change 0
- change 1
