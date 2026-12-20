<!DOCTYPE html PUBLIC "-//W3C//DTD XHTML 1.0 Transitional//EN" "http://www.w3.org/TR/xhtml1/DTD/xhtml1-transitional.dtd">
<html xmlns="http://www.w3.org/1999/xhtml">
<head>
<meta http-equiv="X-UA-Compatible" content="IE=Edge"/>
<meta http-equiv="Content-Type" content="text/html; charset=utf-8" />
<meta HTTP-EQUIV="Pragma" CONTENT="no-cache">
<meta HTTP-EQUIV="Expires" CONTENT="-1">
<link rel="shortcut icon" href="images/favicon.png">
<link rel="icon" href="images/favicon.png">
<title>ASUS Wireless Router - Tailscale Settings</title>
<link rel="stylesheet" type="text/css" href="index_style.css"> 
<link rel="stylesheet" type="text/css" href="form_style.css">
<link rel="stylesheet" type="text/css" href="device-map/device-map.css">
<script type="text/javascript" src="/js/jquery.js"></script>
<script language="JavaScript" type="text/javascript" src="/state.js"></script>
<script type="text/javascript" src="/js/httpApi.js"></script>
<script language="JavaScript" type="text/javascript" src="/help.js"></script>
<script language="JavaScript" type="text/javascript" src="/general.js"></script>
<script language="JavaScript" type="text/javascript" src="/popup.js"></script>
<script language="JavaScript" type="text/javascript" src="/client_function.js"></script>
<script language="JavaScript" type="text/javascript" src="/validator.js"></script>
<style>
.icon_switch {
	border-radius: 50px;
	width: 40px;
	height: 20px;
	position: relative;
	-webkit-transition: all 0.6s;
	transition: all 0.6s;
	cursor: pointer;
	background: #808080;
}

.icon_switch.off {
	background: rgba(127, 143, 164, 1);
}

.icon_switch.on {
	background: rgb(30, 162, 255);
}

.icon_switch.on.rog {
	background: #cf0a2c;
}

.icon_switch.on.tuf {
	background: #D0982C;
}

.icon_switch:before {
	border-radius: 50%;
	display: block;
	position: absolute;
	content: "";
	height: 12px;
	width: 12px;
	left: 4px;
	top: 4px;
	-webkit-transition: 0.6s;
	transition: all 0.6s;
	-webkit-transition-delay: 0.01s;
	transition-delay: 0.01s;
	background: #f7f7f7;
}

.icon_switch.on:before {
	-webkit-transform: translateX(20px);
	-ms-transform: translateX(20px);
	transform: translateX(20px);
}
</style>
<script>

var tailscale_pid = "<% sysinfo("pid.tailscaled"); %>";
var tailscale_ip = '<% nvram_get("tailscale_ip"); %>';
/* C pidof() returns -1 (not 0) when the process is not running */
var tailscale_pid_num = parseInt(tailscale_pid, 10);
var tailscale_busy = false;
var tailscale_status_requesting = false;
var tailscale_check_requested = false;
var tailscale_status_url = 'ajax_tailscale_status.asp';

/* One status request in flight at a time, with a timeout so a slow
   response cannot hold the lock or overwrite fresher state. Returns
   false when a request is already running; callers that must not
   lose their turn (toggle poll, IP sync) retry on their next tick. */
function tailscale_ajax(success, error){
	if(tailscale_status_requesting)
		return false;
	tailscale_status_requesting = true;
	$.ajax({
		url: tailscale_status_url,
		dataType: "script",
		cache: false,
		timeout: 5000,
		success: success,
		error: error,
		complete: function(){ tailscale_status_requesting = false; }
	});
	return true;
}

/* Ask the handler to sync tailscale_ip at most once per sync round:
   initial load, Refresh and the 2-second auto-refresh can all see
   "running but no IP" at the same time. The flag clears once an IP
   appears or the daemon stops (see update_tailscale_display). */
function request_tailscale_check(){
	if(tailscale_check_requested)
		return;
	tailscale_check_requested = true;
	httpApi.nvramSet({"action_mode":"apply","rc_service":"check_tailscale"});
}

function initial(){
	show_menu();
	setInterval(auto_refresh_tailscale_status, 2000);
	/* Same gap as Refresh: if the daemon is running but we have no
	   IP, it was started outside this page and tailscale_ip was never
	   written to NVRAM. Sync it first; otherwise just show the state. */
	if(tailscale_pid_num > 0 && tailscale_ip == ""){
		request_tailscale_check();
		sync_tailscale_ip(3);
		return;
	}
	show_tailscale_status();
}

/* Status wording follows Tailscale official UI: Connected / Not
   Connected. The PID is used internally (to decide the state) but is
   NOT displayed -- the official UI does not show it either; use
   "pidof tailscaled" over SSH if it is ever needed. */
function show_tailscale_status(){
	var status_text = "";
	if(!isNaN(tailscale_pid_num) && tailscale_pid_num > 0){
		status_text = "Connected";
		if(tailscale_ip != "")
			status_text += " - " + tailscale_ip;
	}
	else{
		status_text = "Not Connected";
	}
	document.getElementById("tailscale_status_value").textContent = status_text;
}

/* In-place status (like the OpenVPN client page, which fetches
   ajax_vpn_status.asp): instead of reloading the whole page, fetch
   the dedicated endpoint, which returns only the fresh pid + IP as
   script assignments (upstream convention: dataType "script", no
   regex, no full-page fetch), and update only the two things on
   screen -- the status text and the slider -- then release the busy
   lock. The rest of the page (menu, title, form) never changes, so
   there is nothing to re-render. A failed fetch keeps the last
   known state; the next auto-refresh tick retries.
   The slider is a div whose "on" class IS the toggle state (the click
   handler reads hasClass("on") to decide turn_on), so the in-place
   update must set that class from the fetched pid -- otherwise the
   next click would go the wrong way. */
function update_tailscale_display(pid_num){
	/* tailscale_ip is already updated by the endpoint script fetch
	   (dataType "script" executes its assignments). */
	tailscale_pid_num = pid_num;
	if(pid_num <= 0 || tailscale_ip != "")
		tailscale_check_requested = false;
	show_tailscale_status();
	$("#radio_tailscale_enable").toggleClass("on", pid_num > 0);
	tailscale_busy = false;
}

/* Fetch the endpoint and update the status in place. */
function fetch_tailscale_status(){
	tailscale_ajax(function(){
		var pid_num = parseInt(tailscale_pid, 10);
		if(!isNaN(pid_num))
			update_tailscale_display(pid_num);
	}, function(){
		/* Keep the last known state; auto-refresh retries in 2s. */
	});
}

/* Re-fetch until the IP shows up (or the daemon turns out to be
   stopped). Used after firing check_tailscale: the handler runs in
   the background, so the first fetch may still see the old empty
   NVRAM value. At most 3 tries, 2s apart; if the IP never appears,
   update with whatever we have (Connected with no IP -- same as v7). */
function sync_tailscale_ip(attempts_left){
	var sent = tailscale_ajax(function(){
		var pid_num = parseInt(tailscale_pid, 10);
		if(isNaN(pid_num)){
			if(attempts_left > 0)
				setTimeout(function(){ sync_tailscale_ip(attempts_left - 1); }, 2000);
			else
				tailscale_busy = false;
			return;
		}
		if(pid_num <= 0 || tailscale_ip != "" || attempts_left <= 0){
			update_tailscale_display(pid_num);
			return;
		}
		setTimeout(function(){ sync_tailscale_ip(attempts_left - 1); }, 2000);
	}, function(){
		if(attempts_left > 0)
			setTimeout(function(){ sync_tailscale_ip(attempts_left - 1); }, 2000);
		else
			tailscale_busy = false;
	});
	if(!sent)
		setTimeout(function(){ sync_tailscale_ip(attempts_left); }, 2000);
}

/* Continuous auto-refresh, same 2-second cadence as the VPNStatus
   page. The endpoint returns only pid + IP, so each fetch is tiny.
   Skipped while a toggle is in flight (tailscale_busy) so it cannot
   fight the toggle poll or flip the slider mid-transition. Unlike
   fetch_tailscale_status(), an error here does not reload the page;
   the next tick retries. If the daemon was started outside this
   page and no IP is in NVRAM yet, ask the handler to sync it, same
   as Refresh. */
function auto_refresh_tailscale_status(){
	if(tailscale_busy)
		return;
	tailscale_ajax(function(){
		var pid_num = parseInt(tailscale_pid, 10);
		if(isNaN(pid_num) || tailscale_busy)
			return;
		if(pid_num > 0 && tailscale_ip == "")
			request_tailscale_check();
		update_tailscale_display(pid_num);
	}, function(){});
}

function refresh_tailscale_status(){
	/* If the daemon is running but we have no IP, it was started
	   outside this page (SSH / HA failover / tailmon call S06tailscaled
	   directly, which bypasses service-event, so tailscale_ip was never
	   written to NVRAM). Ask the handler to re-read the IP from the
	   live daemon, then poll until it shows up. rc splits
	   "check_tailscale" into action "" + service "check_tailscale",
	   so the handler's check branch fires (services.c dispatcher). */
	if(tailscale_pid_num > 0 && tailscale_ip == ""){
		request_tailscale_check();
		sync_tailscale_ip(3);
		return;
	}
	fetch_tailscale_status();
}

/* Poll the LIVE pid (fetch the endpoint) until it reaches the target,
   then update the display
   in place. This does NOT wait for service-event to finish:
   S06tailscaled stop can block ~30s after the daemon is already gone.
   Start takes ~10s, stop can take ~30s on AC68U. Timeout (60s) also
   updates in place from the last fetch, so a failed start/stop still
   shows the true live state. cache:false is essential: without it the
   browser can serve a stale cached copy of the page and the poll reads
   an old pid. A fetch that does not contain a pid is treated as
   "unknown" and keeps polling instead of updating. When turning on,
   the pid appears a moment before the service script writes the IP to
   NVRAM, so the poll also waits for the IP (via sync_tailscale_ip)
   instead of stopping at the first pid match and showing "Connected"
   with no IP. */
function poll_tailscale_status(target_running, attempts_left){
	var sent = tailscale_ajax(function(){
		var pid_num = parseInt(tailscale_pid, 10);
		if(isNaN(pid_num)){
			if(attempts_left > 0)
				setTimeout(function(){ poll_tailscale_status(target_running, attempts_left - 1); }, 2000);
			else
				tailscale_busy = false;
			return;
		}
		var is_running = pid_num > 0;
		if(is_running === target_running || attempts_left <= 0){
			if(target_running && is_running && attempts_left > 0 && tailscale_ip == ""){
				sync_tailscale_ip(3);
				return;
			}
			update_tailscale_display(pid_num);
			return;
		}
		setTimeout(function(){ poll_tailscale_status(target_running, attempts_left - 1); }, 2000);
	}, function(){
		if(attempts_left > 0)
			setTimeout(function(){ poll_tailscale_status(target_running, attempts_left - 1); }, 2000);
		else
			tailscale_busy = false;
	});
	if(!sent)
		setTimeout(function(){ poll_tailscale_status(target_running, attempts_left); }, 2000);
}

</script>
</head>

<body onload="initial();" class="bg">
<div id="TopBanner"></div>
<div id="Loading" class="popup_bg"></div>
<iframe name="hidden_frame" id="hidden_frame" src="" width="0" height="0" frameborder="0"></iframe>
<form method="post" name="form" id="ruleForm" action="/start_apply.htm" target="hidden_frame">
<table class="content" align="center" cellpadding="0" cellspacing="0">
	<tr>
		<td width="17">&nbsp;</td>		
		<td valign="top" width="202">	
			<div  id="mainMenu"></div>	
			<div  id="subMenu"></div>		
		</td>						
    <td valign="top">
	<div id="tabMenu" class="submenuBlock"></div>
		<!--===================================Beginning of Main Content===========================================-->
<input type="hidden" name="preferred_lang" id="preferred_lang" value="<% nvram_get("preferred_lang"); %>">
<input type="hidden" name="firmver" value="<% nvram_get("firmver"); %>">
<table width="98%" border="0" align="left" cellpadding="0" cellspacing="0">
	<tr>
		<td valign="top" >
		
		<table width="760px" border="0" cellpadding="4" cellspacing="0" class="FormTitle" id="FormTitle">
		<tbody>
			<tr>
				<td bgcolor="#4D595D" valign="top">
					<div>&nbsp;</div>
					<div class="formfonttitle">VPN - Tailscale Settings</div>
					<div style="margin:10px 0 10px 5px;" class="splitLine"></div>
					<div class="formfontdesc"></div>
					<table id="MainTable1" width="100%" border="1" align="center" cellpadding="4" cellspacing="0" bordercolor="#6b8fa3"  class="FormTable">
						<thead>
						  <tr>
							<td colspan="2">Basic Config</td>
						  </tr>
						</thead>
						<tr>
							<th>Enable Tailscale</th>
							<td>
								<div id="radio_tailscale_enable"></div>
								<script type="text/javascript">
									$("#radio_tailscale_enable").addClass("icon_switch");
									if(!isNaN(tailscale_pid_num) && tailscale_pid_num > 0)
										$("#radio_tailscale_enable").addClass("on");
									else
										$("#radio_tailscale_enable").removeClass("on");
									$("#radio_tailscale_enable").click(function(e){
										e = e || event;
										e.stopPropagation();
										if(tailscale_busy)
											return;
										tailscale_busy = true;
										$(this).toggleClass("on");
										var turn_on = $(this).hasClass("on");
										var obj = {
											"action_mode": "apply",
										};
										obj["rc_service"] = turn_on ? "start_tailscale" : "stop_tailscale";
										httpApi.nvramSet(obj);
										document.getElementById("tailscale_status_value").textContent = turn_on ? "Connecting..." : "Disconnecting...";
										setTimeout(function(){ poll_tailscale_status(turn_on, 29); }, 2000);
									});
								</script>
							</td>
					 	</tr>
						<tr>
							<th>Status</th>
							<td>
								<span id="tailscale_status_value">Checking...</span>
							</td>
						</tr>
					</table>
					<div class="apply_gen">
						<input type="button" class="button_gen" onclick="refresh_tailscale_status();" value="Refresh"/>
					</div>
				</td>
			</tr>
		</tbody>
		</table>
		</td>
        </tr>
      </table>
</form>				
		<!--===================================Ending of Main Content===========================================-->		
	</td>	
    <td width="10" align="center" valign="top">&nbsp;</td>
	</tr>
</table>

<div id="footer"></div>

</body>
</html>
