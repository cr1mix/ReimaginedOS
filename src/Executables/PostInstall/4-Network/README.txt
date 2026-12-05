██╗  ██╗    ███╗   ██╗███████╗████████╗██╗    ██╗ ██████╗ ██████╗ ██╗  ██╗
██║  ██║    ████╗  ██║██╔════╝╚══██╔══╝██║    ██║██╔═══██╗██╔══██╗██║ ██╔╝
███████║    ██╔██╗ ██║█████╗     ██║   ██║ █╗ ██║██║   ██║██████╔╝█████╔╝
╚════██║    ██║╚██╗██║██╔══╝     ██║   ██║███╗██║██║   ██║██╔══██╗██╔═██╗
     ██║    ██║ ╚████║███████╗   ██║   ╚███╔███╔╝╚██████╔╝██║  ██║██║  ██╗
     ╚═╝    ╚═╝  ╚═══╝╚══════╝   ╚═╝    ╚══╝╚══╝  ╚═════╝ ╚═╝  ╚═╝╚═╝  ╚═╝


﻿ReimaginedOS PostInstall - 4-Network (Network)
========================================

Each subfolder is one feature. Open it and run the .cmd:
  *-Enable.cmd  apply the tweak
  *-Disable.cmd  revert to Windows default
  *-Run.cmd      one-shot action (no revert)

Subfolders:
  [Delivery-Optimization-P2P]  Delivery-Optimization-P2P-Disable.cmd, Delivery-Optimization-P2P-Enable.cmd, Delivery-Optimization-P2P.ps1
  [ICMP-Redirect]  ICMP-Redirect-Disable.cmd, ICMP-Redirect-Enable.cmd, ICMP-Redirect.ps1
  [LMHOSTS-Lookup]  LMHOSTS-Lookup-Disable.cmd, LMHOSTS-Lookup-Enable.cmd, LMHOSTS-Lookup.ps1
  [NIC-Green-Ethernet]  NIC-Green-Ethernet-Disable.cmd, NIC-Green-Ethernet-Enable.cmd, NIC-Green-Ethernet.ps1
  [Prefer-IPv4]  Prefer-IPv4-Disable.cmd, Prefer-IPv4-Enable.cmd, Prefer-IPv4.ps1
  [Repair-Network]  Repair-Network-Run.cmd, Repair-Network.ps1
  [SMBv1]  SMBv1-Disable.cmd, SMBv1-Enable.cmd, SMBv1.ps1
  [Teredo]  Teredo-Disable.cmd, Teredo-Enable.cmd, Teredo.ps1

Everything self-elevates to Administrator. Run one thing at a time.
