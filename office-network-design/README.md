# Проект офисной сети

Учебный проект сети офиса примерно на 50 пользователей. Рабочие ПК, серверы, гостевой Wi-Fi, телефоны и управление оборудованием находятся в разных VLAN. Для рабочих устройств предусмотрены DHCP и внутренний DNS, для удалённого доступа - WireGuard.

В папке [configs](./configs/) лежат примеры настроек маршрутизатора Cisco, коммутатора, DNS и VPN.

## Схема сети

```mermaid
flowchart TD
    ISP["ISP / Интернет<br/>Публичный IP: 198.51.100.2/30"]
    WG["Удалённые сотрудники<br/>WireGuard VPN (10.10.250.0/24)"]

    R1["Маршрутизатор / Firewall<br/>Cisco R1 (Router-on-a-Stick)<br/>Gi0/0: WAN | Gi0/1: 802.1Q Trunk"]
    SW1["Управляемый L2-коммутатор<br/>SW-ACCESS-01 (48 портов PoE+)<br/>SVI VLAN 10: 10.10.0.226/28"]

    V10["VLAN 10: Management<br/>10.10.0.224/28<br/>Switch, AP Mgmt, IPMI"]
    V20["VLAN 20: Office PCs<br/>10.10.0.0/26<br/>~50 рабочих станций"]
    V30["VLAN 30: VoIP Telephony<br/>10.10.0.64/26<br/>IP-телефоны (Voice VLAN)"]
    V40["VLAN 40: Servers<br/>10.10.0.192/27<br/>DNS/AD, DB, App, Asterisk PBX"]
    V50["VLAN 50: Guest Wi-Fi<br/>10.10.0.128/26<br/>Точки доступа (изоляция ACL)"]

    ISP <-->|WAN / NAT PAT| R1
    WG -.->|UDP 51820| R1
    R1 <-->|802.1Q Trunk: VLAN 10,20,30,40,50| SW1

    SW1 --- V10
    SW1 --- V20
    SW1 --- V30
    SW1 --- V40
    SW1 --- V50
```
