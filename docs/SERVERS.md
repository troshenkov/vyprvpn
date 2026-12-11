# VyprVPN server zones

All 73 server locations, by region. The **ID** is what you give to `up`:

```
vyprvpn.sh up de1          # by ID
vyprvpn.sh up germany      # by name, or part of it (the "Client name" column)
vyprvpn.sh list europe     # live list from VyprVPN, with health, filtered
```

Sources, both read on 2026-12-10:

- VyprVPN support, "What are the VyprVPN server addresses?" (last updated 2026-10-27):
  <https://support.vyprvpn.com/hc/en-us/articles/360037728912>. Regions, cities and the `vyprvpn.com` hostnames come from here.
- `vyprvpn-wireguard-go list` (client v0.2.2). The client names come from here. All 73 IDs are in both lists, and all 73 were `HEALTHY`.

The live list is the one that counts: VyprVPN adds and removes locations, so run `vyprvpn.sh list` when in doubt.

## Things to know

- **The Netherlands is `eu1`**, not `nl1`.
- **Two hostnames per server.** The support page lists `<id>.vyprvpn.com` (used by the OpenVPN, IKEv2 and manual setups). The WireGuard client shows `<id>.vpn.goldenfrog.com` (Golden Frog is the company behind VyprVPN). The ID is the same in both, and the ID is all `up` needs.
- **The client groups regions differently.** It has no Middle East or Central America: it files those under Asia and North America, and it puts the Marshall Islands under Asia. So `list asia` also shows Israel and Qatar. The tables below use the support page's regions.
- **Only the U.S. and Australia have more than one location.** Everywhere else `<country code>1` is the only server.
- **City names are VyprVPN's.** These pages don't say whether a location is a physical server in that city or a virtual one.
- U.S. numbering doesn't follow geography: `us1` Los Angeles, `us2` Washington, `us3` Austin, `us4` Miami, `us5` New York, `us6` Chicago, `us7` San Francisco, `us8` Seattle.


## North America (10)

| ID | Location (support page) | Client name | Hostname |
|---|---|---|---|
| `ca1` | Canada - Toronto | Canada | `ca1.vyprvpn.com` |
| `mx1` | Mexico - Mexico City | Mexico | `mx1.vyprvpn.com` |
| `us3` | U.S. - Austin, TX | USA - Austin | `us3.vyprvpn.com` |
| `us6` | U.S. - Chicago, IL | USA - Chicago | `us6.vyprvpn.com` |
| `us1` | U.S. - Los Angeles, CA | USA - Los Angeles | `us1.vyprvpn.com` |
| `us4` | U.S. - Miami, FL | USA - Miami | `us4.vyprvpn.com` |
| `us5` | U.S. - New York City, NY | USA - New York | `us5.vyprvpn.com` |
| `us7` | U.S. - San Francisco, CA | USA - San Francisco | `us7.vyprvpn.com` |
| `us8` | U.S. - Seattle, WA | USA - Seattle | `us8.vyprvpn.com` |
| `us2` | U.S. - Washington, DC | USA - Washington | `us2.vyprvpn.com` |

## Central America (3)

| ID | Location (support page) | Client name | Hostname |
|---|---|---|---|
| `cr1` | Costa Rica - San José | Costa Rica | `cr1.vyprvpn.com` |
| `sv1` | El Salvador - San Salvador | El Salvador | `sv1.vyprvpn.com` |
| `pa1` | Panama - Panama City | Panama | `pa1.vyprvpn.com` |

## South America (4)

| ID | Location (support page) | Client name | Hostname |
|---|---|---|---|
| `ar1` | Argentina - Buenos Aires | Argentina | `ar1.vyprvpn.com` |
| `br1` | Brazil - São Paulo | Brazil | `br1.vyprvpn.com` |
| `co1` | Colombia - Bogotá | Colombia | `co1.vyprvpn.com` |
| `uy1` | Uruguay - Montevideo | Uruguay | `uy1.vyprvpn.com` |

## Europe (30)

| ID | Location (support page) | Client name | Hostname |
|---|---|---|---|
| `at1` | Austria - Vienna | Austria | `at1.vyprvpn.com` |
| `be1` | Belgium - Brussels | Belgium | `be1.vyprvpn.com` |
| `bg1` | Bulgaria - Sofia | Bulgaria | `bg1.vyprvpn.com` |
| `cz1` | Czech Republic - Prague | Czech Republic | `cz1.vyprvpn.com` |
| `dk1` | Denmark - Copenhagen | Denmark | `dk1.vyprvpn.com` |
| `fi1` | Finland - Helsinki | Finland | `fi1.vyprvpn.com` |
| `fr1` | France - Paris | France | `fr1.vyprvpn.com` |
| `de1` | Germany - Frankfurt | Germany | `de1.vyprvpn.com` |
| `gr1` | Greece - Athens | Greece | `gr1.vyprvpn.com` |
| `is1` | Iceland - Reykjavík | Iceland | `is1.vyprvpn.com` |
| `ie1` | Ireland - Dublin | Ireland | `ie1.vyprvpn.com` |
| `it1` | Italy - Rome | Italy | `it1.vyprvpn.com` |
| `lv1` | Latvia - Riga | Latvia | `lv1.vyprvpn.com` |
| `li1` | Liechtenstein - Schaan | Liechtenstein | `li1.vyprvpn.com` |
| `lt1` | Lithuania - Vilnius | Lithuania | `lt1.vyprvpn.com` |
| `lu1` | Luxembourg - Luxembourg City | Luxembourg | `lu1.vyprvpn.com` |
| `eu1` | Netherlands - Amsterdam | Netherlands | `eu1.vyprvpn.com` |
| `no1` | Norway - Oslo | Norway | `no1.vyprvpn.com` |
| `pl1` | Poland - Warsaw | Poland | `pl1.vyprvpn.com` |
| `pt1` | Portugal - Lisbon | Portugal | `pt1.vyprvpn.com` |
| `ro1` | Romania - Bucharest | Romania | `ro1.vyprvpn.com` |
| `ru1` | Russia - Moscow | Russia | `ru1.vyprvpn.com` |
| `sk1` | Slovakia - Bratislava | Slovakia | `sk1.vyprvpn.com` |
| `si1` | Slovenia - Ljubljana | Slovenia | `si1.vyprvpn.com` |
| `es1` | Spain - Madrid | Spain | `es1.vyprvpn.com` |
| `se1` | Sweden - Stockholm | Sweden | `se1.vyprvpn.com` |
| `ch1` | Switzerland - Zurich | Switzerland | `ch1.vyprvpn.com` |
| `tr1` | Turkey - Istanbul | Turkey | `tr1.vyprvpn.com` |
| `uk1` | U.K. - London | United Kingdom | `uk1.vyprvpn.com` |
| `ua1` | Ukraine - Kiev | Ukraine | `ua1.vyprvpn.com` |

## Middle East (5)

| ID | Location (support page) | Client name | Hostname |
|---|---|---|---|
| `bh1` | Bahrain - Manama | Bahrain | `bh1.vyprvpn.com` |
| `il1` | Israel - Tel Aviv | Israel | `il1.vyprvpn.com` |
| `qa1` | Qatar - Doha | Qatar | `qa1.vyprvpn.com` |
| `sa1` | Saudi Arabia - Riyadh | Saudi Arabia | `sa1.vyprvpn.com` |
| `ae1` | UAE - Dubai | United Arab Emirates | `ae1.vyprvpn.com` |

## Asia (14)

| ID | Location (support page) | Client name | Hostname |
|---|---|---|---|
| `hk1` | Asia - Hong Kong | Hong Kong | `hk1.vyprvpn.com` |
| `in1` | India - Mumbai | India | `in1.vyprvpn.com` |
| `id1` | Indonesia - Jakarta | Indonesia | `id1.vyprvpn.com` |
| `jp1` | Japan - Tokyo | Japan | `jp1.vyprvpn.com` |
| `mo1` | Macau - Macau | Macao | `mo1.vyprvpn.com` |
| `my1` | Malaysia - Kuala Lumpur | Malaysia | `my1.vyprvpn.com` |
| `mv1` | Maldives - Malé | Maldives | `mv1.vyprvpn.com` |
| `pk1` | Pakistan - Karachi | Pakistan | `pk1.vyprvpn.com` |
| `ph1` | Philippines - Manila | Philippines | `ph1.vyprvpn.com` |
| `sg1` | Singapore - Singapore | Singapore | `sg1.vyprvpn.com` |
| `kr1` | South Korea - Seoul | South Korea | `kr1.vyprvpn.com` |
| `tw1` | Taiwan - Taipei | Taiwan | `tw1.vyprvpn.com` |
| `th1` | Thailand - Bangkok | Thailand | `th1.vyprvpn.com` |
| `vn1` | Vietnam - Hanoi | Vietnam | `vn1.vyprvpn.com` |

## Oceania (5)

| ID | Location (support page) | Client name | Hostname |
|---|---|---|---|
| `au2` | Australia - Melbourne | Australia - Melbourne | `au2.vyprvpn.com` |
| `au3` | Australia - Perth | Australia - Perth | `au3.vyprvpn.com` |
| `au1` | Australia - Sydney | Australia - Sydney | `au1.vyprvpn.com` |
| `mh1` | Marshall Islands - Majuro | Marshall Islands | `mh1.vyprvpn.com` |
| `nz1` | New Zealand - Auckland | New Zealand | `nz1.vyprvpn.com` |

## Africa (2)

| ID | Location (support page) | Client name | Hostname |
|---|---|---|---|
| `dz1` | Algeria - Algiers | Algeria | `dz1.vyprvpn.com` |
| `eg1` | Egypt - Cairo | Egypt | `eg1.vyprvpn.com` |
