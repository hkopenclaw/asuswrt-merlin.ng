/* Tailscale status endpoint (upstream convention, like
   ajax_vpn_status.asp: script assignments, fetched with dataType
   "script" -- the assignments update the page's globals directly,
   no regex, no JSON, no full-page fetch). */
tailscale_pid = "<% sysinfo("pid.tailscaled"); %>";
tailscale_ip = '<% nvram_get("tailscale_ip"); %>';
