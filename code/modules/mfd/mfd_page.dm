// ============================================================
// The multi-function display's window (mfd.dm, docs/vehicle-mfd.md)
// ------------------------------------------------------------
// A glass screen in a bezel. The strip above it names the display ("MFD 1/2")
// and the vehicle; the soft keys under it turn the pages (one key a page, the
// shown one lit, the number keys do the same) and open the other display.
// The bottom line of the screen is the page's status line, where a refusal
// from the server shows for a few seconds.
//
// A page is drawn by its own renderer when it has one (PAGES in the script:
// DRIVE, LINE and STOP, the train's; FLIGHT, ILS and AUTO, the aircraft's)
// and by the generic one when it has none: its
// reading as a table of names and values, lists flattened, so a vehicle's new
// page shows before it gets art.
//
// - DRIVE: speed dial, regulator, reverser, brake, the gauges for the kind of
//   engine, the train's figures, what the cab reads ahead, every warning and
//   a key for every control at the viewer's station. W/S or up/down work the
//   regulator, space brakes, R reverser, H whistle, L headlamp, B bell, X sand.
// - LINE: a scope of the track ahead, the train at the bottom and its heading
//   up the screen: the path, the legs of switches not taken, switches, signals,
//   station boards, a train in the way, the end of the track or the map's
//   edge, and how far the train runs if the brake goes on now. Beside it the
//   same things listed by distance, and the range keys.
// - STOP: the last tiles up to standing cars, a station board or the end of
//   the track, as the docking view does it for pods. A strip of the rails with
//   the train at its foot, the chosen stop marked across them and the run the
//   brake would need drawn up from the train (red once it passes the mark);
//   the tiles left in large figures, the time to run, the room in hand, a band
//   that says BRAKE NOW, the closing speed against the limit to buffer up, a
//   lamp for each thing the stop asks for with the fault of the first dark one
//   under them, the places to stop at (click one to choose it) and the same
//   control keys and keyboard as DRIVE.
// - FLIGHT (aircraft_mfd.dm): a height tape with her own height large on it,
//   the ground under her, the highest ground ahead beside it, the height she
//   is set to hold and her ceiling; the flight state and the autopilot as
//   annunciators; a compass with the heading and its runway number; the
//   throttle gears with the stall and landing gears marked and the ground
//   speed; fuel, endurance and the engine; every warning and the pilot's
//   keys. W/S or up/down work the throttle, A/D or left/right turn, Q/E or
//   PageUp/PageDown climb (takeoff on the ground) and descend.
// - ILS: the cross-pointer of the tuned approach, a needle for the beam and
//   one for the glide path with a flag for each that is not received; the
//   lamps of approach mode and the markers; the tuned approach's figures and
//   a band that says what to do; the approaches to tune, nearest first (click
//   one); keys for approach mode, ILS off and sending word ahead.
// - AUTO: what the autopilot is doing, large; a plot of the land, north up,
//   with her, the runways and the way each is landed on, and the edge or
//   runway the plan flies for; the plan's legs; the runways a plan can end on
//   (click one to reckon the trip: fuel needed against fuel held) and the
//   keys to set, force, cancel and refresh.
//   On the aircraft's pages a passenger sees the keys dark: only the pilot
//   works them.
//
// One block of data where the server puts the first reading: REF, this
// display's ref for the links, and FIRST (mfd.dm reading()). The server calls
// mfdData(json) with each later reading and mfdSay(text) with a refusal.
// Raw string: no DM interpolation inside, and never a double quote followed
// by a closing brace. Plain ES5 for the embedded browser.
// ============================================================

/// Returns the HTML page source of the multi-function display.
/proc/vehicle_mfd_page()
	return @{"<!DOCTYPE html>
<html><head><meta charset='utf-8'><meta http-equiv='X-UA-Compatible' content='IE=edge'><title>Display</title><style>
html,body{height:100%}
body{background:#15191c;color:#9fe8f0;font-family:Consolas,'Lucida Console','Courier New',monospace;font-size:12px;margin:0;overflow:hidden;-ms-user-select:none;user-select:none}
#bezel{display:flex;flex-direction:column;height:100%;box-sizing:border-box;padding:0 10px;background:#1b2024;border:1px solid #2e363b;border-bottom-color:#0b0d0f;border-right-color:#0b0d0f}
#top{flex:0 0 26px;height:26px;line-height:26px;display:flex;white-space:nowrap;color:#8d979c;letter-spacing:2px;font-size:11px}
#slot{flex:0 0 auto;color:#c9d2d6}
#title{flex:1 1 0;min-width:0;text-align:center;overflow:hidden;text-overflow:ellipsis;color:#c9d2d6;padding:0 12px}
#pname{flex:0 0 auto;color:#ffb53d}
#screen{flex:1 1 0;min-height:0;display:flex;flex-direction:column;background:#050b0f;border:2px solid #06090b;border-radius:5px;box-shadow:0 0 0 1px #343d43;overflow:hidden}
#view{flex:1 1 0;min-height:0;position:relative}
.pg{position:absolute;left:0;top:0;right:0;bottom:0;padding:8px 8px 6px 8px;box-sizing:border-box;display:none;overflow:hidden}
#status{flex:0 0 32px;height:32px;box-sizing:border-box;border-top:1px solid #1c4a55;margin:0 8px;padding:2px 2px 0 2px;font-size:11px;line-height:14px;color:#4f8f9a;overflow:hidden}
#status.say{color:#ff8a70}
#keys{flex:0 0 46px;height:46px;display:flex;align-items:center}
.sk{flex:0 0 auto;min-width:92px;height:30px;line-height:26px;box-sizing:border-box;margin-right:8px;padding:0 10px;text-align:center;background:#2a3136;border:1px solid #454f55;border-bottom-color:#0c0f11;border-right-color:#0c0f11;border-radius:3px;color:#aab4b9;font-family:inherit;font-size:12px;letter-spacing:1px;cursor:pointer;white-space:nowrap;position:relative}
.sk small{color:#6d787e;font-size:10px;margin-right:6px}
.sk:hover{color:#ffffff;border-color:#7d8a91}
.sk:active{background:#1c2226}
.sk.cur{color:#9fe8f0;background:#1e282d;border-color:#2a7f8f}
.sk.cur:before{content:'';position:absolute;left:8px;right:8px;top:-9px;height:3px;background:#9fe8f0}
.sk.off{color:#596267;cursor:default;border-color:#30383d}
.sk.off:hover{color:#596267;border-color:#30383d}
#kfill{flex:1 1 0}
#brand{flex:0 0 auto;color:#596267;font-size:10px;letter-spacing:2px;margin-right:12px}
.col{display:flex;flex-direction:column;height:100%}
.sec{border:1px solid #1c4a55;margin-bottom:6px;background:#07121a}
.sec h2{font-size:11px;font-weight:normal;letter-spacing:2px;margin:0;padding:2px 6px;color:#04090c;background:#2a7f8f;white-space:nowrap;overflow:hidden}
.sec h2 span{float:right;letter-spacing:0}
.in{padding:5px 6px}
.k{color:#4f8f9a;letter-spacing:1px;font-size:10px}
.v{color:#e6fdff;font-size:14px}
.v small{color:#4f8f9a;font-size:11px}
.bad{color:#ff7a66!important}
.amb{color:#ffc869!important}
.ok{color:#7be495!important}
.dim{color:#4f8f9a!important}
.g{display:flex;flex-wrap:wrap}
.c{flex:0 0 50%;width:50%;box-sizing:border-box;padding:2px 2px 4px 2px;white-space:nowrap;display:flex;justify-content:space-between;align-items:baseline}
.c.odd{padding-right:12px}
.c.even{padding-left:12px}
.c.wide{flex:0 0 100%;width:100%}
.gr{display:flex;justify-content:space-between;align-items:baseline;white-space:nowrap}
.bar{position:relative;height:11px;border:1px solid #2a7f8f;margin:3px 0 10px 0;background:#04090c}
.bar i{position:absolute;left:0;top:0;bottom:0;background:#9fe8f0}
.bar b{position:absolute;top:-3px;bottom:-3px;width:2px;margin-left:-1px;background:#ff5d4a}
.bar b.g2{background:#7be495}
.lamps{display:flex;flex-wrap:wrap}
.lamp{flex:0 0 auto;margin:0 4px 5px 0;padding:4px 6px;border:1px solid #1c4a55;color:#35626c;font-size:11px;letter-spacing:1px;white-space:nowrap}
.lamp.lit{border-color:#9fe8f0;color:#04090c;background:#9fe8f0}
.lamp.red{border-color:#ff5d4a;color:#04090c;background:#ff5d4a}
.lamp.amber{border-color:#ffb53d;color:#04090c;background:#ffb53d}
.lamp.green{border-color:#7be495;color:#04090c;background:#7be495}
#d_left{flex:0 0 258px;width:258px}
#d_mid{flex:0 0 246px;width:246px;margin-left:8px}
#d_right{flex:1 1 0;min-width:0;margin-left:8px}
#dial{display:block;width:244px;height:226px}
.fill{flex:1 1 0;min-height:0;margin-bottom:0}
#notches{display:flex}
.nt{flex:1 1 0;height:20px;line-height:20px;text-align:center;border:1px solid #1c4a55;margin-right:4px;color:#35626c}
.nt.last{margin-right:0}
.nt.lit{background:#ffb53d;border-color:#ffb53d;color:#04090c}
.nt.zero.lit{background:#7be495;border-color:#7be495}
.two{display:flex}
.two .half{flex:1 1 0;min-width:0}
.big{display:inline-block;min-width:26px;height:26px;line-height:26px;padding:0 6px;text-align:center;border:1px solid #1c4a55;color:#35626c;font-size:15px;margin-right:4px}
.big.lit{background:#9fe8f0;border-color:#9fe8f0;color:#04090c}
.big.amber{background:#ffb53d;border-color:#ffb53d;color:#04090c}
.big.red{background:#ff5d4a;border-color:#ff5d4a;color:#04090c}
.line{padding:3px 2px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;display:flex;justify-content:space-between}
#warns{overflow:hidden}
.w{padding:4px 6px;margin-bottom:4px;border-left:4px solid;background:#0b1a22;letter-spacing:1px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.wg{display:flex;flex-wrap:wrap;margin-right:-4px}
.wg .w{flex:0 0 auto;width:calc(50% - 4px);box-sizing:border-box;margin-right:4px}
#ctl,#sctl{display:flex;flex-wrap:wrap;margin-right:-4px}
button{background:#0b1d26;color:#9fe8f0;border:1px solid #2a7f8f;font-family:inherit;font-size:11px;cursor:pointer;margin:0 4px 4px 0;padding:0 5px;height:30px;white-space:nowrap;overflow:hidden;text-align:left}
button:hover{border-color:#e6fdff;color:#e6fdff}
button:active,button.hit{background:#9fe8f0;color:#04090c}
button.on{background:#2a7f8f;color:#04090c}
button.stop{border-color:#ffb53d;color:#ffc869}
button.stop.on{background:#ffb53d;color:#04090c}
#ctl button,#sctl button{flex:0 0 auto;width:calc(50% - 4px);box-sizing:border-box}
#ctl button u,#sctl button u{float:right;text-decoration:none;color:#4f8f9a;font-size:10px}
#ctl button:hover u,#ctl button:active u,#sctl button:hover u,#sctl button:active u{color:inherit}
#watch,.watch{color:#ffc869;padding:6px 2px;line-height:16px}
#khelp,#skhelp{color:#4f8f9a;font-size:10px;line-height:13px;margin-top:2px}
#scopebox{flex:1 1 0;min-width:0;height:100%;position:relative;border:1px solid #1c4a55;background:#03070a;box-sizing:border-box}
#scope{display:block;position:absolute;left:0;top:0}
#l_side{flex:0 0 232px;width:232px;margin-left:8px}
#items{overflow:hidden}
.it{display:flex;padding:2px 2px;white-space:nowrap;border-bottom:1px solid #0e2a33}
.it .n{flex:0 0 34px;width:34px;text-align:right;margin-right:8px;color:#e6fdff}
.it .t{flex:1 1 0;min-width:0;overflow:hidden;text-overflow:ellipsis;letter-spacing:1px}
.it.cut{border-bottom:1px dashed;border-top:1px dashed;margin-top:-1px}
#ranges{display:flex}
#ranges button{flex:1 1 0;text-align:center;margin:0 4px 0 0}
#ranges button.last{margin-right:0}
#gen{display:flex;height:100%}
.gcol{flex:1 1 0;min-width:0;margin-right:10px}
.gcol.last{margin-right:0}
.gt{display:flex;padding:2px 4px;border-bottom:1px solid #0e2a33;white-space:nowrap;height:15px;line-height:15px}
.gt .gk{flex:0 0 42%;width:42%;overflow:hidden;text-overflow:ellipsis;color:#4f8f9a;letter-spacing:1px;font-size:11px}
.gt .gv{flex:1 1 0;min-width:0;overflow:hidden;text-overflow:ellipsis;color:#e6fdff;text-align:right}
#none{position:absolute;left:0;right:0;top:45%;text-align:center;color:#4f8f9a;letter-spacing:3px}
#s_left{flex:0 0 200px;width:200px}
#s_mid{flex:1 1 0;min-width:0;margin-left:8px}
#s_right{flex:0 0 306px;width:306px;margin-left:8px}
#stripbox{flex:1 1 0;min-height:0;position:relative;background:#03070a}
#strip{display:block;position:absolute;left:0;top:0}
#s_fig{display:flex;align-items:center}
#s_bigbox{flex:0 0 132px;width:132px;text-align:center;overflow:hidden}
#s_big{font-size:92px;line-height:104px;height:104px;margin:-8px 0 -6px 0;color:#e6fdff;letter-spacing:-4px;white-space:nowrap;overflow:hidden}
#s_unit{font-size:10px;letter-spacing:1px;color:#4f8f9a;white-space:nowrap;padding-bottom:2px}
#s_side{flex:1 1 0;min-width:0;margin-left:10px;border-left:1px solid #0e2a33;padding-left:10px}
#s_side .c{padding:9px 0}
#s_alert{flex:0 0 52px;height:52px;box-sizing:border-box;border:1px solid #1c4a55;margin-bottom:6px;padding:0 10px;display:flex;align-items:center;justify-content:space-between;white-space:nowrap;overflow:hidden;color:#4f8f9a;background:#07121a;letter-spacing:1px}
#s_alert b{font-size:21px;letter-spacing:2px}
#s_big.none{font-size:48px;letter-spacing:0;color:#4f8f9a}
#s_alert.red{background:#ff5d4a;border-color:#ff5d4a;color:#04090c}
#s_alert.amber{border-color:#ffb53d;color:#ffc869}
#s_alert.green{border-color:#7be495;color:#7be495}
.sx{position:relative;height:13px;margin-top:-7px;font-size:10px;letter-spacing:1px}
.sx span{position:absolute;top:0;white-space:nowrap}
#s_note{color:#4f8f9a;font-size:11px;line-height:14px;height:28px;overflow:hidden}
.lamp.next{border-color:#ffb53d;color:#ffc869}
#s_lamps .lamp{padding:5px 9px;font-size:12px}
#s_fault{height:32px;line-height:16px;font-size:12px;color:#ffc869;padding:0 2px;overflow:hidden}
#s_targets{overflow:hidden}
.tg{display:flex;align-items:center;height:28px;box-sizing:border-box;padding:0 6px;margin-bottom:4px;border:1px solid #0e2a33;white-space:nowrap;cursor:pointer}
.tg:hover{border-color:#9fe8f0}
.tg.on{background:#1f1a0a;border-color:#ffb53d;color:#ffc869;cursor:default}
.tg .tk{flex:0 0 46px;width:46px;font-size:10px;letter-spacing:1px;color:#4f8f9a}
.tg .tn{flex:1 1 0;min-width:0;overflow:hidden;text-overflow:ellipsis;letter-spacing:1px}
.tg .ta{flex:0 0 auto;margin-left:6px;color:#e6fdff;font-size:14px}
.tg.more{cursor:default;border-style:dashed;color:#4f8f9a}
button.now{border-color:#ff5d4a;color:#ff7a66}
#sctl button u{position:relative;background:inherit;padding-left:5px}
#f_left{flex:0 0 214px;width:214px}
#f_mid{flex:1 1 0;min-width:0;margin-left:8px}
#f_right{flex:0 0 270px;width:270px;margin-left:8px}
#i_left{flex:0 0 300px;width:300px}
#i_mid{flex:1 1 0;min-width:0;margin-left:8px}
#i_right{flex:0 0 262px;width:262px;margin-left:8px}
#a_left{flex:1 1 0;min-width:0}
#a_right{flex:0 0 318px;width:318px;margin-left:8px}
.cvbox{flex:1 1 0;min-height:0;position:relative;background:#03070a}
.cvbox canvas{display:block;position:absolute;left:0;top:0}
.secf{display:flex;flex-direction:column}
.anrow{flex:0 0 52px;height:52px;display:flex;margin-bottom:6px}
.an{flex:1 1 0;min-width:0;box-sizing:border-box;border:1px solid #1c4a55;background:#07121a;padding:5px 10px 0 10px;white-space:nowrap;overflow:hidden;color:#4f8f9a;letter-spacing:1px;font-size:10px;line-height:13px}
.an.fix{flex:0 0 150px;width:150px}
.an.r{margin-left:6px}
.an b{display:block;font-size:21px;line-height:26px;letter-spacing:2px;color:#e6fdff;overflow:hidden;text-overflow:ellipsis}
.an.cyan{border-color:#9fe8f0}
.an.cyan b{color:#9fe8f0}
.an.green{border-color:#7be495}
.an.green b{color:#7be495}
.an.amber{border-color:#ffb53d}
.an.amber b{color:#ffc869}
.an.red{background:#ff5d4a;border-color:#ff5d4a;color:#04090c}
.an.red b{color:#04090c}
.an.off b{color:#4f8f9a}
#f_hd{display:flex;align-items:center}
#f_rose{flex:0 0 108px;display:block;width:108px;height:108px}
#f_hside{flex:1 1 0;min-width:0;margin-left:12px;border-left:1px solid #0e2a33;padding-left:12px}
#f_hw{font-size:30px;line-height:34px;color:#e6fdff;letter-spacing:2px;white-space:nowrap;overflow:hidden}
#f_notches{display:flex}
.nt.fst{box-shadow:inset 0 -3px 0 #ff5d4a}
.nt.fld{box-shadow:inset 0 3px 0 #7be495}
.nt.fst.fld{box-shadow:inset 0 -3px 0 #ff5d4a,inset 0 3px 0 #7be495}
.nt.low.lit{background:#ff5d4a;border-color:#ff5d4a}
.fm{display:flex;justify-content:space-between;white-space:nowrap;font-size:10px;letter-spacing:1px;line-height:13px;margin-top:3px;overflow:hidden}
.fts{display:flex;margin-top:6px}
.ft{flex:1 1 0;min-width:0;box-sizing:border-box;border:1px solid #0e2a33;padding:4px 8px 3px 8px;white-space:nowrap;overflow:hidden}
.ft.r{margin-left:6px}
.ft b{display:block;font-weight:normal;font-size:24px;line-height:28px;color:#e6fdff}
.ft b small{font-size:11px;color:#4f8f9a}
.pad{display:flex;flex-wrap:wrap;margin-right:-4px}
.pad button{flex:0 0 auto;width:calc(50% - 4px);box-sizing:border-box}
.pad button.wide{width:calc(100% - 4px)}
.pad button.tall{height:42px;line-height:15px;white-space:normal}
.pad button u{float:right;text-decoration:none;color:#4f8f9a;font-size:10px}
.pad button:hover u,.pad button:active u{color:inherit}
.pad button small{display:block;font-size:10px;color:#4f8f9a;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
button.dis,button.dis:hover,button.dis:active{background:#07121a;color:#35626c;border-color:#1c4a55;cursor:default}
button.dis u,button.dis:hover u{color:#35626c}
.khelp{color:#4f8f9a;font-size:10px;line-height:13px;margin-top:2px}
.tg.dark{color:#35626c}
.tg.dark .ta{color:#35626c}
.tg.ro,.tg.ro:hover{cursor:default;border-color:#0e2a33}
.tg.on.ro,.tg.on.ro:hover{border-color:#ffb53d}
.tg .tw{flex:0 0 auto;margin-left:6px;font-size:10px;letter-spacing:1px;color:#4f8f9a}
#i_name{font-size:22px;line-height:26px;color:#e6fdff;letter-spacing:1px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;margin-bottom:2px}
#i_edge{padding:3px 2px 0 2px;border-top:1px solid #0e2a33;margin-top:2px}
.lk{font-size:10px;letter-spacing:1px;color:#4f8f9a;margin:1px 0 4px 0}
#i_list,#a_dests{overflow:hidden}
.it.now{background:#1f1a0a;color:#ffc869}
.it.now .n{color:#ffc869}
#a_sum{color:#4f8f9a;font-size:11px;line-height:14px;height:42px;overflow:hidden}
#a_legs{overflow:hidden}
.an b small{font-size:11px;letter-spacing:1px}
.tg.sm{height:24px;margin-bottom:3px}
.pad.fk button{height:38px}
.pad.four button{width:calc(25% - 4px);text-align:center}
#f_warns .w{white-space:normal;line-height:15px}
#i_edge .v{display:block;font-size:12px;letter-spacing:1px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;padding-top:1px}
</style></head><body><div id='bezel'>
<div id='top'><span id='slot'></span><span id='title'></span><span id='pname'></span></div>
<div id='screen'><div id='view'>
<div class='pg' id='p_DRIVE'><div style='display:flex;height:100%'>
<div class='col' id='d_left'>
<div class='sec'><h2>SPEED <span id='d_on'></span></h2><div class='in' style='padding:2px 6px'><canvas id='dial' width='244' height='226'></canvas></div></div>
<div class='sec'><h2>REGULATOR <span id='d_notch'></span></h2><div class='in'><div id='notches'></div></div></div>
<div class='sec'><h2>REVERSER AND BRAKE</h2><div class='in'><div class='two'><div class='half' id='d_rev'></div><div class='half' id='d_brake' style='text-align:right'></div></div></div></div>
<div class='sec fill'><h2>LAMPS</h2><div class='in' style='padding-bottom:1px'><div class='lamps' id='d_lamps'></div></div></div>
</div>
<div class='col' id='d_mid'>
<div class='sec'><h2 id='d_gh'>GAUGES</h2><div class='in' id='d_gauges'></div></div>
<div class='sec'><h2>TRAIN</h2><div class='in'><div class='g' id='d_train'></div></div></div>
<div class='sec fill'><h2>AHEAD</h2><div class='in' id='d_ahead'></div></div>
</div>
<div class='col' id='d_right'>
<div class='sec'><h2>WARNINGS <span id='d_wn'></span></h2><div class='in' style='padding-bottom:2px'><div id='warns'></div></div></div>
<div class='sec fill'><h2>CONTROLS <span id='d_st'></span></h2><div class='in'><div id='ctl'></div><div id='khelp'></div></div></div>
</div></div></div>
<div class='pg' id='p_LINE'><div style='display:flex;height:100%'>
<div id='scopebox'><canvas id='scope' width='10' height='10'></canvas></div>
<div class='col' id='l_side'>
<div class='sec'><h2>RUNNING</h2><div class='in'><div class='g' id='l_run'></div></div></div>
<div class='sec' style='flex:1 1 0;min-height:0;display:flex;flex-direction:column'><h2>AHEAD <span>tiles</span></h2><div class='in' id='items' style='flex:1 1 0;min-height:0'></div></div>
<div class='sec' style='margin-bottom:0'><h2>RANGE <span>tiles</span></h2><div class='in'><div id='ranges'></div></div></div>
</div></div></div>
<div class='pg' id='p_STOP'><div style='display:flex;height:100%'>
<div class='col' id='s_left'><div class='sec fill' style='display:flex;flex-direction:column'><h2>APPROACH <span id='s_scale'></span></h2><div id='stripbox'><canvas id='strip' width='10' height='10'></canvas></div></div></div>
<div class='col' id='s_mid'>
<div class='sec'><h2>TO THE STOP <span id='s_name'></span></h2><div class='in' style='padding:8px 6px'><div id='s_fig'><div id='s_bigbox'><div id='s_big'></div><div id='s_unit'></div></div><div id='s_side'></div></div></div></div>
<div id='s_alert'></div>
<div class='sec'><h2>CLOSING <span id='s_kmh'></span></h2><div class='in' id='s_close'></div></div>
<div class='sec'><h2>STOP LAMPS <span id='s_ready'></span></h2><div class='in' style='padding-bottom:3px'><div class='lamps' id='s_lamps'></div><div id='s_fault'></div><div class='g' id='s_cars'></div></div></div>
<div class='sec fill'><h2>REVERSER, REGULATOR AND BRAKE</h2><div class='in'><div class='two'><div class='half' id='s_rev'></div><div class='half' id='s_brake' style='text-align:right'></div></div></div></div>
</div>
<div class='col' id='s_right'>
<div class='sec' style='flex:1 1 0;min-height:0;display:flex;flex-direction:column'><h2>STOP AT <span>tiles</span></h2><div class='in' id='s_targets' style='flex:1 1 0;min-height:0'></div></div>
<div class='sec' style='margin-bottom:0'><h2>CONTROLS <span id='s_st'></span></h2><div class='in'><div id='sctl'></div><div id='skhelp'></div></div></div>
</div></div></div>
<div class='pg' id='p_FLIGHT'><div style='display:flex;height:100%'>
<div class='col' id='f_left'>
<div class='sec secf' style='flex:1 1 0;min-height:0'><h2>ALTITUDE <span id='f_clr'></span></h2><div class='cvbox' id='f_tapebox'><canvas id='f_tape' width='10' height='10'></canvas></div></div>
<div class='sec' style='margin-bottom:0'><h2>HEIGHTS</h2><div class='in' style='padding-bottom:1px'><div class='g' id='f_hts'></div></div></div>
</div>
<div class='col' id='f_mid'>
<div class='anrow'><div class='an' id='f_state'></div><div class='an r' id='f_auto'></div></div>
<div class='sec'><h2>HEADING <span id='f_rwy'></span></h2><div class='in'><div id='f_hd'><canvas id='f_rose' width='108' height='108'></canvas><div id='f_hside'><div id='f_hw'></div><div id='f_hc'></div></div></div></div></div>
<div class='sec'><h2>THROTTLE <span id='f_gear'></span></h2><div class='in'><div id='f_notches'></div><div class='fm' id='f_marks'></div><div class='fts' id='f_spd'></div></div></div>
<div class='sec fill'><h2>ENGINE AND FUEL <span id='f_eng'></span></h2><div class='in' id='f_fuel'></div></div>
</div>
<div class='col' id='f_right'>
<div class='sec'><h2>WARNINGS <span id='f_wn'></span></h2><div class='in' style='padding-bottom:2px'><div id='f_warns'></div></div></div>
<div class='sec fill'><h2>CONTROLS <span id='f_who'></span></h2><div class='in'><div class='pad fk' id='f_ctl'></div><div id='f_note'></div><div class='khelp' id='f_help'></div></div></div>
</div></div></div>
<div class='pg' id='p_ILS'><div style='display:flex;height:100%'>
<div class='col' id='i_left'>
<div class='sec secf' style='flex:0 0 310px;height:310px;box-sizing:border-box'><h2>CROSS-POINTER <span id='i_sig'></span></h2><div class='cvbox' id='i_xpbox'><canvas id='i_xp' width='10' height='10'></canvas></div></div>
<div class='sec fill'><h2>APPROACH MODE <span id='i_ga'></span></h2><div class='in' style='padding-bottom:0'><div class='lamps' id='i_mode'></div><div class='lk'>MARKERS</div><div class='lamps' id='i_mk'></div><div class='g' id='i_slow'></div><div id='i_edge'></div></div></div>
</div>
<div class='col' id='i_mid'>
<div class='sec'><h2>TUNED <span id='i_land'></span></h2><div class='in'><div id='i_name'></div><div class='g' id='i_figs'></div></div></div>
<div class='anrow'><div class='an' id='i_band'></div></div>
<div class='sec fill'><h2>RECEIVER <span id='i_who'></span></h2><div class='in'><div class='pad' id='i_ctl'></div><div id='i_note'></div></div></div>
</div>
<div class='col' id='i_right'>
<div class='sec fill secf'><h2>APPROACHES <span>tiles</span></h2><div class='in' id='i_list' style='flex:1 1 0;min-height:0'></div></div>
</div></div></div>
<div class='pg' id='p_AUTO'><div style='display:flex;height:100%'>
<div class='col' id='a_left'>
<div class='anrow'><div class='an' id='a_stat'></div><div class='an fix r' id='a_fuel'></div></div>
<div class='sec secf' style='flex:1 1 0;min-height:0'><h2>THE LAND <span id='a_size'></span></h2><div class='cvbox' id='a_plotbox'><canvas id='a_plot' width='10' height='10'></canvas></div></div>
<div class='sec' style='margin-bottom:0'><h2>AUTOPILOT <span id='a_who'></span></h2><div class='in' style='padding-bottom:1px'><div class='pad four' id='a_ctl'></div><div id='a_note'></div></div></div>
</div>
<div class='col' id='a_right'>
<div class='sec'><h2>FLIGHT PLAN <span id='a_pl'></span></h2><div class='in' id='a_legs'></div></div>
<div class='sec secf' style='flex:1 1 0;min-height:0'><h2>RUNWAYS TO FLY TO <span>crossings</span></h2><div class='in' id='a_dests' style='flex:1 1 0;min-height:0'></div></div>
<div class='sec' style='margin-bottom:0'><h2>THE TRIP <span id='a_trip'></span></h2><div class='in' id='a_pick' style='padding-bottom:3px'></div></div>
</div></div></div>
<div class='pg' id='p_GEN'><div id='gen'></div></div>
<div class='pg' id='p_NONE'><div id='none'>NO PAGE TO SHOW</div></div>
</div><div id='status'></div></div>
<div id='keys'></div>
</div>
<script>
var DATA=@@DATA@@;var REF=DATA.REF;var R=DATA.FIRST||{};var SAID='',saidAt=0,keysSig='',SHOWN='';
var C={bg:'#03070a',grid:'#0e2a33',ring:'#1c4a55',mid:'#2a7f8f',dim:'#4f8f9a',fg:'#9fe8f0',hot:'#e6fdff',amber:'#ffb53d',red:'#ff5d4a',green:'#7be495',bed:'#0d2630',stub:'#4d93a1'};
var FONT='Consolas,\'Lucida Console\',\'Courier New\',monospace';
function $(i){return document.getElementById(i);}
function esc(t){return String(t).replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/>/g,'&gt;').replace(/'/g,'&#39;');}
function num(n,d){n=Number(n);if(isNaN(n))return '-';return n.toFixed(d||0);}
function pct(n){return Math.round(Math.max(0,Math.min(1,Number(n)||0))*100);}
function go(order,v){location.href='byond://?src='+REF+';mfd='+order+';p='+encodeURIComponent(R.page||'')+(v===undefined||v===null||v===''?'':';v='+encodeURIComponent(v));}
function mfdData(j){try{R=JSON.parse(j)||{};}catch(e){return;}render();}
function mfdSay(t){SAID=String(t||'');saidAt=new Date().getTime();status();}
function flash(id){var e=$(id);if(!e)return;e.className+=' hit';setTimeout(function(){e.className=e.className.replace(' hit','');},120);}
function colour(c,or){return /^#[0-9a-fA-F]{3,8}$/.test(String(c))?c:or;}

// ---- the frame
function frame(){
var ps=R.pages||[],i,h='',other=R.slot==1?2:1,sig=ps.join('|')+'#'+R.page+'#'+R.other+'#'+R.slot;
$('slot').innerHTML='MFD '+(R.slot||1)+'/'+(R.slots||2);
$('title').innerHTML=esc(R.title||'').toUpperCase();
$('pname').innerHTML=esc(R.page||'');
if(sig==keysSig)return;keysSig=sig;
for(i=0;i<ps.length;i++)h+='<div class="sk'+(ps[i]==R.page?' cur':'')+'" onclick="turn('+i+')"><small>'+(i+1)+'</small>'+esc(ps[i])+'</div>';
h+='<div id="kfill"></div><div id="brand">MULTI-FUNCTION DISPLAY</div>';
if((R.slots||2)>1)h+=R.other?'<div class="sk off" style="margin-right:0">MFD '+other+' IS OPEN</div>':'<div class="sk" style="margin-right:0" onclick="go(\'other\')" title="Open a second display window">OPEN MFD '+other+'</div>';
$('keys').innerHTML=h;
}
function turn(i){var ps=R.pages||[];if(i>=0&&i<ps.length&&ps[i]!=R.page)go('page',ps[i]);}
function status(){
var now=new Date().getTime(),e=$('status');
if(SAID&&now-saidAt<5000){e.className='say';e.innerHTML=esc(SAID);return;}
SAID='';e.className='';
var d=R.d||{},t='';
if(R.page=='DRIVE')t=d.summary||'';
else if(R.page=='LINE')t='The track ahead the way the reverser is set, the train at the foot of the scope. The bright run from the train is where it would stop if the brake went on now.';
else if(R.page=='STOP')t='The last tiles up to the stop chosen on the right, the train at the foot of the strip. The bright run from the train is what the brake needs if it goes on now: keep it short of the mark.';
else if(R.page=='FLIGHT')t='The tape reads her height against the ground under her, the highest ground ahead, the height she is set to hold and her ceiling.'+(d.heli?'':' In the air she stalls under gear '+fig(d.stall)+'; she lands at gear '+fig(d.land)+' or under.');
else if(R.page=='ILS')t='The needles show where the beam and the glide path lie from her: fly toward them. Each dot is a tile off the centreline or a level off the path.';
else if(R.page=='AUTO')t=d.pick&&d.pick.summary?d.pick.summary:'The land from above, north up: her, the runways with the way each is landed on, and the edge or runway the plan flies for. Pick a runway to reckon the trip, then set the plan.';
e.innerHTML=esc(t);
}
function render(){
var id=!R.page?'NONE':PAGES[R.page]?R.page:'GEN',ids=['DRIVE','LINE','STOP','FLIGHT','ILS','AUTO','GEN','NONE'],i;
for(i=0;i<ids.length;i++)$('p_'+ids[i]).style.display=ids[i]==id?'block':'none';
SHOWN=id;frame();
try{if(id=='GEN')generic(R.d||{});else if(id!='NONE')PAGES[id](R.d||{});}catch(e){}
status();
}

// ---- any page without a renderer of its own: names and values
function word(v){if(v===null||v===undefined)return '-';if(v===true)return 'YES';if(v===false)return 'NO';return String(v);}
function plain(v){return v===null||typeof v!='object';}
function flat(o,pre,out){
var k,v,i,all;
for(k in o){if(!Object.prototype.hasOwnProperty.call(o,k))continue;v=o[k];
var name=(o instanceof Array)?pre+'['+(Number(k)+1)+']':(pre?pre+'.':'')+k;
if(plain(v)){out.push([name,word(v)]);continue;}
if(v instanceof Array){all=true;for(i=0;i<v.length;i++)if(!plain(v[i]))all=false;
if(all){out.push([name,v.length?v.join(', '):'-']);continue;}
if(v.length>12){flat(v.slice(0,12),name,out);out.push([name,'... '+(v.length-12)+' more']);continue;}}
flat(v,name,out);}
}
function generic(d){
var rows=[],i,c,h='',box=$('p_GEN'),per=Math.max(4,Math.floor((box.clientHeight-10)/20)),cols=2;
flat(d,'',rows);
if(rows.length>per*2)cols=3;
if(!rows.length){$('gen').innerHTML='<div class="dim" style="padding:6px">This page reads nothing just now.</div>';return;}
var cap=per*cols,more=rows.length-cap;if(more>0)rows=rows.slice(0,cap-1);
for(c=0;c<cols;c++){h+='<div class="gcol'+(c==cols-1?' last':'')+'">';
for(i=c*per;i<Math.min(rows.length,(c+1)*per);i++)h+='<div class="gt"><span class="gk" title="'+esc(rows[i][0])+'">'+esc(rows[i][0].replace(/_/g,' ')).toUpperCase()+'</span><span class="gv" title="'+esc(rows[i][1])+'">'+esc(rows[i][1])+'</span></div>';
if(c==cols-1&&more>0)h+='<div class="gt"><span class="gk">...</span><span class="gv dim">'+(more+1)+' more not shown</span></div>';
h+='</div>';}
$('gen').innerHTML=h;
}

// ---- DRIVE
var SHORT=[['reverser',/^Reverser to /],['whistle',/^Sound the /],['headlamp',/^(Light|Put out) the headlamp$/],['injector',/^Injector (on|off)$/]];
var KEYS=[[87,'Throttle up','W'],[38,'Throttle up','W'],[83,'Throttle down','S'],[40,'Throttle down','S'],[32,'Brake','SPACE'],[82,'reverser','R'],[72,'whistle','H'],[76,'headlamp','L'],[66,'Ring the bell','B'],[88,'Sand the rails','X']];
function ctlIndex(name){
var cs=(R.d&&R.d.controls)||[],i,j;
for(j=0;j<SHORT.length;j++)if(SHORT[j][0]==name){for(i=0;i<cs.length;i++)if(SHORT[j][1].test(cs[i]))return i;return -1;}
for(i=0;i<cs.length;i++)if(cs[i]==name)return i;return -1;
}
function keyOf(text){
var i,j,name=text;
for(j=0;j<SHORT.length;j++)if(SHORT[j][1].test(text))name=SHORT[j][0];
for(i=0;i<KEYS.length;i++)if(KEYS[i][1]==name)return KEYS[i][2];return '';
}
function ctl(i){var cs=(R.d&&R.d.controls)||[];if((R.page=='DRIVE'||R.page=='STOP')&&i>=0&&i<cs.length)go('control',cs[i]);}
function bar(label,share,right,marks,low){
var p=pct(share),i,h='<div class="gr"><span class="k">'+label+'</span><span class="v'+(low!==undefined&&share<low?' bad':'')+'">'+right+'</span></div><div class="bar"><i style="width:'+p+'%;background:'+(low!==undefined&&share<low?C.red:C.fg)+'"></i>';
for(i=0;marks&&i<marks.length;i++)h+='<b'+(marks[i][1]?' class="g2"':'')+' style="left:'+(marks[i][0]*100)+'%"></b>';
return h+'</div>';
}
function cell(k,v,cls,pos){return '<div class="c'+(pos?' '+pos:'')+'"><span class="k">'+k+'</span><span class="v'+(cls?' '+cls:'')+'">'+v+'</span></div>';}
function lampH(t,cls){return '<div class="lamp'+(cls?' '+cls:'')+'">'+t+'</div>';}
function dial(d){
var cv=$('dial'),g=cv.getContext('2d'),W=cv.width,H=cv.height,cx=W/2,cy=116,r=104,top=Number(d.top)||0,sp=Number(d.speed)||0,i;
if(top<=0)top=Math.max(10,sp);
var share=Math.max(0,Math.min(1,sp/top)),steps=[5,10,20,25,50,100,200,500],step=steps[steps.length-1];
for(i=0;i<steps.length;i++)if(top/steps[i]<=8){step=steps[i];break;}
function ang(s){return (-120+240*s)*Math.PI/180;}
function pt(s,rad){var a=ang(s);return [cx+Math.sin(a)*rad,cy-Math.cos(a)*rad];}
g.setTransform(1,0,0,1,0,0);g.clearRect(0,0,W,H);
// the scale: a dim arc, lit as far as the needle
g.lineWidth=7;g.strokeStyle=C.grid;g.beginPath();g.arc(cx,cy,r,ang(0)-Math.PI/2,ang(1)-Math.PI/2);g.stroke();
if(share>0){g.strokeStyle=C.mid;g.beginPath();g.arc(cx,cy,r,ang(0)-Math.PI/2,ang(share)-Math.PI/2);g.stroke();}
g.font='11px '+FONT;g.textAlign='center';g.textBaseline='middle';
var minor=step/((step==25||step==5)?5:2),v,a,b;
for(v=0;v<=top+0.001;v+=minor){var major=Math.abs(v/step-Math.round(v/step))<0.001;
a=pt(v/top,r-4);b=pt(v/top,r-(major?14:9));g.strokeStyle=major?C.fg:C.dim;g.lineWidth=major?2:1;g.beginPath();g.moveTo(a[0],a[1]);g.lineTo(b[0],b[1]);g.stroke();
if(major){b=pt(v/top,r-27);g.fillStyle=C.dim;g.fillText(String(Math.round(v)),b[0],b[1]);}}
// the needle
a=pt(share,r-16);b=pt(share,-14);g.strokeStyle=C.hot;g.lineWidth=3;g.beginPath();g.moveTo(b[0],b[1]);g.lineTo(a[0],a[1]);g.stroke();
g.fillStyle=C.amber;g.beginPath();g.arc(cx,cy,5,0,Math.PI*2);g.fill();
// the figure
g.fillStyle=C.hot;g.font='bold 44px '+FONT;g.textBaseline='alphabetic';g.fillText(String(Math.round(sp)),cx,cy+76);
g.fillStyle=C.dim;g.font='11px '+FONT;g.fillText('km/h',cx,cy+94);
}
function drive(d){
var i,h='',kind=d.kind||'motor',steam=kind=='steam',n=Number(d.notches)||0,th=Number(d.throttle)||0;
dial(d);
$('d_on').innerHTML=d.on?(steam?'IN STEAM':kind=='electric'?'COLLECTOR UP':'ENGINE RUNNING'):(steam?'FIRE OUT':kind=='electric'?'COLLECTOR DOWN':'ENGINE OFF');
$('d_notch').innerHTML=th?'NOTCH '+th+' OF '+n:'CLOSED';
for(i=0;i<=n;i++)h+='<div class="nt'+(i==0?' zero':'')+(i==n?' last':'')+(i<=th&&(i>0||th==0)?' lit':'')+'">'+(i==0?'SHUT':i)+'</div>';
$('notches').innerHTML=h;
$('d_rev').innerHTML='<span class="big'+(d.reverser>0?' lit':'')+'">F</span><span class="big'+(d.reverser>0?'':' amber')+'">R</span> <span class="k">'+(d.reverser>0?'FORWARD':'BACKWARD')+'</span>';
$('d_brake').innerHTML='<span class="k">BRAKE</span> <span class="big'+(d.braking?' red':'')+'" style="margin:0 0 0 4px">'+(d.braking?'ON':'OFF')+'</span>';
$('d_lamps').innerHTML=lampH('HEADLAMP',d.headlamp?'amber':'')+lampH('SANDING',d.sanding?'amber':'')+lampH('WHEEL SLIP',d.slip?'red':'')+(steam?lampH('INJECTOR',d.injector?'green':''):'')+(kind=='electric'?lampH('LINE LIVE',d.line?'green':''):'');
// the gauges for the kind of engine
h='';var store=d.fuel_store?esc(d.fuel_store).toUpperCase():'FUEL',left=(d.fuel_left!==undefined&&d.fuel_left!==null&&d.fuel_max)?num(d.fuel_left,d.fuel_left<100?1:0)+' <small>/ '+num(d.fuel_max)+'</small>':pct(d.fuel)+' <small>%</small>';
if(steam){$('d_gh').innerHTML='BOILER';
h+=bar('PRESSURE',d.pressure,pct(d.pressure)+' <small>%</small>',[[0.15,0],[0.6,1]],0.15);
h+=bar('BOILER GLASS',d.glass,pct(d.glass)+' <small>%</small>',[[0.25,0]],0.25);
h+=bar('TANK',d.tank,pct(d.tank)+' <small>%</small>',null,0.1);
h+=bar('FIRE &middot; '+store,d.fuel,left,[[0.15,0]],0.15);
h+='<div class="gr" style="margin-top:-2px"><span class="k">INJECTOR</span><span class="v '+(d.injector?'ok':'amb')+'">'+(d.injector?'FEEDING':'OFF')+'</span></div>';}
else if(kind=='electric'){$('d_gh').innerHTML='LINE';
h+='<div class="gr"><span class="k">LINE POWER</span><span class="v '+(d.line?'ok':'bad')+'">'+(d.line?'LIVE':'DEAD')+'</span></div><div class="bar"><i style="width:'+(d.line?100:0)+'%;background:'+C.green+'"></i><b style="left:15%"></b><b class="g2" style="left:70%"></b></div>';
if(d.fuel_max)h+=bar(store,d.fuel,left,[[0.15,0]],0.15);}
else{$('d_gh').innerHTML=kind=='diesel'?'DIESEL':'MOTOR';
h+=bar(store,d.fuel,left,[[0.15,0]],0.15);
h+='<div class="gr" style="margin-top:-2px"><span class="k">FUEL LEFT</span><span class="v'+(d.fuel<0.15?' bad':'')+'">'+pct(d.fuel)+' <small>%</small></span></div>';}
$('d_gauges').innerHTML=h;
// the train
var stop=d.stop,pull=d.pull;
h=cell('SAND',d.sand>0?num(d.sand,d.sand%1?1:0):'NONE',d.sand>0?'':'dim','wide')+cell('HANDBRAKES',d.handbrakes?d.handbrakes+' <small>ON</small>':'OFF',d.handbrakes?'amb':'','wide');
h+=cell('WEIGHT',num(d.weight),'','wide')+cell('PULL TO LOAD',pull===null||pull===undefined?'<small>- -</small>':'&times;'+num(pull,2),pull!==null&&pull!==undefined&&pull<1?'bad':'','wide');
h+=cell('STOPS IN',stop===null||stop===undefined?'<small>WILL NOT HOLD</small>':stop>0?num(stop,stop<10?1:0)+' <small>tiles</small>':'<small>'+(d.speed>0?'- -':'STANDING')+'</small>',stop===null||stop===undefined?'bad':'','wide');
$('d_train').innerHTML=h;
// what the cab reads ahead
h='';var ah=[];
if(d.signal)ah.push([d.signal.tiles,'SIGNAL '+(d.signal.clear?'CLEAR':'DANGER'),d.signal.clear?'ok':'bad']);
if(d.station&&typeof d.station=='object')ah.push([d.station.tiles,'STATION '+esc(d.station.name).toUpperCase(),'']);
if(d['switch'])ah.push([d['switch'].tiles,'SWITCH '+esc(d['switch'].set).toUpperCase(),d['switch'].set=='straight'?'':'amb']);
if(d.end!==undefined&&d.end!==null)ah.push([d.end,'TRACK ENDS','bad']);
if(d.border)ah.push([Math.round(d.border.tiles),esc(d.border.place).toUpperCase()+' '+borderWord(d.border),d.border.state=='READY'?'ok':d.border.state=='CLOSED'?'bad':'amb']);
ah.sort(function(a,b){return a[0]-b[0];});
for(i=0;i<ah.length&&i<5;i++)h+='<div class="line '+ah[i][2]+'"><span>'+ah[i][1]+'</span><span>'+ah[i][0]+'</span></div>';
$('d_ahead').innerHTML=h||'<div class="line dim"><span>Nothing in sight.</span></div>';
// every warning
var ws=d.warn||[];h='';$('d_wn').innerHTML=ws.length?String(ws.length):'';
for(i=0;i<ws.length;i++){var wc=colour(ws[i][1],'#ffc040');h+='<div class="w" style="color:'+wc+';border-left-color:'+wc+'">'+esc(ws[i][0])+'</div>';}
$('warns').className=ws.length>5?'wg':'';
$('warns').innerHTML=h||'<div class="w ok" style="border-left-color:#7be495">ALL IN ORDER</div>';
// a key for every control at this station
var cs=d.controls||[],names={all:'ALL TO HAND',driver:'DRIVER\'S STAND',fire:'FIREBOX DOOR',fireman:'FIREMAN\'S SIDE'};
$('d_st').innerHTML=typeof d.stand=='string'&&cs.length?(names[d.stand]||esc(d.stand).toUpperCase()):'';
h='';var any=false;
for(i=0;i<cs.length;i++){var key=keyOf(cs[i]),cls=cs[i]=='Brake'?'stop'+(d.braking?' on':''):(cs[i]=='Sand the rails'&&d.sanding)?'on':'';if(key)any=true;
h+='<button id="cb'+i+'" class="'+cls+'" onclick="ctl('+i+')" title="'+esc(cs[i])+'">'+(key?'<u>'+key+'</u>':'')+esc(cs[i])+'</button>';}
$('ctl').innerHTML=h||'<div id="watch">Watching only - the controls are at the driver\'s stand</div>';
$('khelp').innerHTML=any?'Keys work while this window has the focus. W S or up down: regulator.':'';
}
function borderWord(b){return b.state=='WAKING'?'WAKING'+(b.eta>0?' '+Math.round(b.eta)+'S':''):String(b.state||'');}

// ---- LINE
function line(d){
var i,h='',rs=d.ranges||[];
h=cell('SPEED',num(d.speed)+' <small>km/h</small>','','wide')+cell('REVERSER',d.reverser>0?'FORWARD':'BACKWARD',d.reverser>0?'':'amb','wide');
$('l_run').innerHTML=h;
h='';for(i=0;i<rs.length;i++)h+='<button id="rg'+i+'" class="'+(rs[i]==d.range?'on':'')+(i==rs.length-1?' last':'')+'" onclick="go(\'range\','+Number(rs[i])+')">'+Number(rs[i])+'</button>';
$('ranges').innerHTML=h;
var path=d.path&&d.path.length?d.path:[[0,0]],last=path.length-1,stop=d.stop;
// what the train must stop short of
var hazard=null,haz=function(n){if(n!==null&&n!==undefined&&(hazard===null||n<hazard))hazard=n;};
var posts=d.posts||[],sws=d.switches||[],its=[];
for(i=0;i<posts.length;i++){if(posts[i].kind=='signal'){its.push([posts[i].at,'SIGNAL '+(posts[i].clear?'CLEAR':'DANGER'),posts[i].clear?C.green:C.red]);if(!posts[i].clear)haz(posts[i].at);}
else its.push([posts[i].at,'STATION '+String(posts[i].name||'').toUpperCase(),C.hot]);}
for(i=0;i<sws.length;i++)its.push([sws[i].at,sws[i].facing?'SWITCH '+String(sws[i].set).toUpperCase():'TRAILING SWITCH',sws[i].facing?(sws[i].set=='straight'?C.fg:C.amber):C.dim]);
if(d.block!==null&&d.block!==undefined){its.push([d.block,'TRAIN ON THE LINE',C.red]);haz(d.block);}
if(d.end){its.push([d.end.at,d.end.edge?'EDGE OF THE MAP':'TRACK ENDS',d.end.edge?C.amber:C.red]);if(!d.end.edge||(d.border&&d.border.state=='CLOSED')||!d.border)haz(d.end.at);}
if(d.border)its.push([Math.round(d.border.tiles),String(d.border.place).toUpperCase()+' '+borderWord(d.border),d.border.state=='READY'?C.green:d.border.state=='CLOSED'?C.red:C.amber]);
var over=stop>0&&hazard!==null&&stop>=hazard,stopC=stop===null?C.red:over?C.red:C.hot;
if(stop>0)its.push([stop,'- STOPS HERE -',stopC,1]);
its.sort(function(a,b){return a[0]-b[0]||(a[3]?1:0)-(b[3]?1:0);});
h='';var room=Math.max(3,Math.floor(($('items').clientHeight-2)/20));
if(d.derailed)h='<div class="it" style="color:'+C.red+'"><span class="t">DERAILED</span></div>';
else{if(stop===null)h+='<div class="it cut" style="color:'+C.red+'"><span class="t">THE BRAKE WILL NOT HOLD HER</span></div>';
for(i=0;i<its.length&&i<room;i++)h+='<div class="it'+(its[i][3]?' cut':'')+'" style="color:'+its[i][2]+'"><span class="n"'+(its[i][3]?' style="color:'+its[i][2]+'"':'')+'>'+num(its[i][0])+'</span><span class="t">'+esc(its[i][1])+'</span></div>';
if(!its.length&&stop!==null)h='<div class="it dim"><span class="t">'+(last>0?'A clear road.':'No track ahead.')+'</span></div>';}
$('items').innerHTML=h;
scope(d,path,stop,stopC);
}
function scope(d,path,stop,stopC){
var box=$('scopebox'),cv=$('scope'),W=box.clientWidth,H=box.clientHeight,i,j;
if(W<50||H<50)return;
if(cv.width!=W||cv.height!=H){cv.width=W;cv.height=H;}
var g=cv.getContext('2d');g.setTransform(1,0,0,1,0,0);g.fillStyle=C.bg;g.fillRect(0,0,W,H);
g.lineJoin='round';g.lineCap='round';g.textBaseline='alphabetic';
if(d.derailed){g.fillStyle=C.red;g.textAlign='center';g.font='bold 54px '+FONT;g.fillText('DERAILED',W/2,H/2);
g.font='13px '+FONT;g.fillStyle=C.amber;g.fillText('She is off the rails. Nothing ahead can be read.',W/2,H/2+30);
g.strokeStyle=C.red;g.lineWidth=3;g.strokeRect(W/2-215,H/2-62,430,110);return;}
var range=Number(d.range)||40,up=d.up||1,fx=((up&4)?1:0)-((up&8)?1:0),fy=((up&1)?1:0)-((up&2)?1:0),fl=Math.sqrt(fx*fx+fy*fy);
if(!fl){fx=0;fy=1;fl=1;}fx/=fl;fy/=fl;
function rot(p){return [p[0]*fy-p[1]*fx,p[0]*fx+p[1]*fy];}
// fit: the range up the screen, and the whole path in sight when it bends away
var x0=0,x1=0,y0=0,y1=0,stubs=d.stubs||[],posts=d.posts||[],sws=d.switches||[];
function grow(p){var r=rot(p);if(r[0]<x0)x0=r[0];if(r[0]>x1)x1=r[0];if(r[1]<y0)y0=r[1];if(r[1]>y1)y1=r[1];}
for(i=0;i<path.length;i++)grow(path[i]);
for(i=0;i<stubs.length;i++)for(j=0;j<stubs[i].length;j++)grow(stubs[i][j]);
for(i=0;i<posts.length;i++)grow([posts[i].x,posts[i].y]);
var pl=44,pr=16,pt=30,pb=46,S=Math.min((H-pt-pb)/Math.max(range,y1-y0),(W-pl-pr-24)/Math.max(1,x1-x0+2));
var oy=H-pb+y0*S,mid=pl+(W-pl-pr)/2,ox=Math.max(pl+12+S-x0*S,Math.min(W-pr-12-S-x1*S,mid));
if(pl+12+S-x0*S>W-pr-12-S-x1*S)ox=mid-(x0+x1)/2*S;
function P(p){var r=rot(p);return [ox+r[0]*S,oy-r[1]*S];}
var pts=[];for(i=0;i<path.length;i++)pts.push(P(path[i]));
var last=pts.length-1;
function at(n){n=Math.max(0,Math.min(last,n));var a=Math.floor(n),b=Math.min(last,a+1),t=n-a;return [pts[a][0]+(pts[b][0]-pts[a][0])*t,pts[a][1]+(pts[b][1]-pts[a][1])*t];}
function tan(n){var a=Math.max(0,Math.min(last-1,Math.floor(n-0.001)));if(last<1)return [0,-1];var dx=pts[a+1][0]-pts[a][0],dy=pts[a+1][1]-pts[a][1],l=Math.sqrt(dx*dx+dy*dy)||1;return [dx/l,dy/l];}
function trace(list,from,to){g.beginPath();for(var q=from;q<=to;q++){if(q==from)g.moveTo(list[q][0],list[q][1]);else g.lineTo(list[q][0],list[q][1]);}}
// labels keep clear of one another
var taken=[];
function label(text,x,y,col,side,bold){
g.font=(bold?'bold ':'')+'11px '+FONT;var w=g.measureText(text).width+6,lx=side<0?x-w:x,k,m,hit;
if(lx+w>W-4){lx=x-w-(side>0?20:0);}if(lx<pl-6)lx=pl-6;
for(k=0;k<8;k++){hit=false;for(m=0;m<taken.length;m++)if(lx<taken[m][0]+taken[m][2]&&lx+w>taken[m][0]&&y-11<taken[m][1]+2&&y+2>taken[m][1]-11){hit=true;break;}if(!hit)break;y+=13;}
taken.push([lx,y,w]);
g.fillStyle='rgba(3,7,10,0.82)';g.fillRect(lx,y-10,w,13);g.fillStyle=col;g.textAlign='left';g.fillText(text,lx+3,y);
}
// distance lines
var step=range<=20?5:range<=40?10:20,v;
g.font='10px '+FONT;g.textAlign='right';g.lineWidth=1;
for(v=step;v<=Math.max(range,y1);v+=step){var gy=Math.round(oy-v*S)+0.5;if(gy<14)break;g.strokeStyle=C.grid;g.beginPath();g.moveTo(pl-6,gy);g.lineTo(W-6,gy);g.stroke();g.fillStyle=C.dim;g.fillText(String(v),pl-10,gy+3);}
g.strokeStyle=C.ring;g.beginPath();g.moveTo(pl-6.5,14);g.lineTo(pl-6.5,H-10);g.stroke();
// the legs the switches do not take
var bedW=Math.max(6,Math.min(16,S*0.7));
for(i=0;i<stubs.length;i++){var sp=[],best=-1,bd=1e9;for(j=0;j<stubs[i].length;j++)sp.push(P(stubs[i][j]));if(!sp.length)continue;
for(j=0;j<=last;j++){var ddx=stubs[i][0][0]-path[j][0],ddy=stubs[i][0][1]-path[j][1],dd=ddx*ddx+ddy*ddy;if(dd<bd){bd=dd;best=j;}}
if(best>=0&&bd<=2.01)sp.unshift(pts[best]);
g.strokeStyle=C.bed;g.lineWidth=bedW*0.7;trace(sp,0,sp.length-1);g.stroke();
g.strokeStyle=C.stub;g.lineWidth=1.5;if(g.setLineDash)g.setLineDash([5,4]);trace(sp,0,sp.length-1);g.stroke();if(g.setLineDash)g.setLineDash([]);}
// the road she will take
if(last>0){g.strokeStyle=C.bed;g.lineWidth=bedW;trace(pts,0,last);g.stroke();
g.strokeStyle=C.fg;g.lineWidth=2;trace(pts,0,last);g.stroke();
if(!d.end){var e=pts[last],et=tan(last);g.strokeStyle=C.dim;g.lineWidth=2;if(g.setLineDash)g.setLineDash([2,5]);g.beginPath();g.moveTo(e[0],e[1]);g.lineTo(e[0]+et[0]*18,e[1]+et[1]*18);g.stroke();if(g.setLineDash)g.setLineDash([]);}}
// where she stops if the brake goes on now
if(stop>0&&last>0){var sn=Math.min(stop,last),se=at(sn),st=tan(sn),full=Math.floor(sn);
g.strokeStyle=stopC;g.globalAlpha=0.9;g.lineWidth=5;g.beginPath();g.moveTo(pts[0][0],pts[0][1]);for(j=1;j<=full;j++)g.lineTo(pts[j][0],pts[j][1]);g.lineTo(se[0],se[1]);g.stroke();g.globalAlpha=1;
if(stop<=last){g.lineWidth=3;g.beginPath();g.moveTo(se[0]-st[1]*11,se[1]+st[0]*11);g.lineTo(se[0]+st[1]*11,se[1]-st[0]*11);g.stroke();}}
// trailing switches small, facing ones marked with how they lie
for(i=0;i<sws.length;i++){var sw=sws[i],sp2=at(sw.at);
if(!sw.facing){g.fillStyle=C.bg;g.strokeStyle=C.dim;g.lineWidth=1.5;g.beginPath();g.arc(sp2[0],sp2[1],3.5,0,Math.PI*2);g.fill();g.stroke();continue;}
var sc=sw.set=='straight'?C.fg:C.amber,tt=tan(sw.at+1),sd=sw.set=='left'?-1:sw.set=='right'?1:0;
g.fillStyle=C.bg;g.strokeStyle=sc;g.lineWidth=2;g.beginPath();g.moveTo(sp2[0],sp2[1]-8);g.lineTo(sp2[0]+8,sp2[1]);g.lineTo(sp2[0],sp2[1]+8);g.lineTo(sp2[0]-8,sp2[1]);g.closePath();g.fill();g.stroke();
g.fillStyle=sc;g.beginPath();g.arc(sp2[0],sp2[1],2.5,0,Math.PI*2);g.fill();
label('SW '+String(sw.set).toUpperCase()+' '+sw.at,sp2[0]+(sd<0?-14:14),sp2[1]+4,sc,sd<0?-1:1,1);}
// signals and station boards
for(i=0;i<posts.length;i++){var po=posts[i],pp=P([po.x,po.y]),pa=at(po.at),side=pp[0]<pa[0]-1?-1:1;
if(Math.abs(pp[0]-pa[0])<10&&Math.abs(pp[1]-pa[1])<10){pp=[pa[0]+side*14,pa[1]];}
g.strokeStyle=C.dim;g.lineWidth=1;g.beginPath();g.moveTo(pa[0],pa[1]);g.lineTo(pp[0],pp[1]);g.stroke();
if(po.kind=='signal'){var lc=po.clear?C.green:C.red;g.fillStyle=C.bg;g.beginPath();g.arc(pp[0],pp[1],8,0,Math.PI*2);g.fill();
g.strokeStyle=lc;g.lineWidth=1.5;g.beginPath();g.arc(pp[0],pp[1],7.5,0,Math.PI*2);g.stroke();g.fillStyle=lc;g.beginPath();g.arc(pp[0],pp[1],4.5,0,Math.PI*2);g.fill();
label((po.clear?'CLEAR ':'DANGER ')+po.at,pp[0]+side*12,pp[1]+4,lc,side,!po.clear);}
else{g.fillStyle=C.bg;g.strokeStyle=C.hot;g.lineWidth=1.5;g.fillRect(pp[0]-7,pp[1]-5,14,10);g.strokeRect(pp[0]-7,pp[1]-5,14,10);g.beginPath();g.moveTo(pp[0]-4,pp[1]);g.lineTo(pp[0]+4,pp[1]);g.stroke();
label(String(po.name||'STATION').toUpperCase()+' '+po.at,pp[0]+side*12,pp[1]+4,C.hot,side);}}
// a train in the way
if(d.block!==null&&d.block!==undefined){var bp=at(d.block),bs=Math.max(8,Math.min(13,S*0.6));
g.fillStyle=C.bg;g.strokeStyle=C.red;g.lineWidth=2;g.fillRect(bp[0]-bs,bp[1]-bs,bs*2,bs*2);g.strokeRect(bp[0]-bs,bp[1]-bs,bs*2,bs*2);
g.beginPath();g.moveTo(bp[0]-bs,bp[1]-bs);g.lineTo(bp[0]+bs,bp[1]+bs);g.moveTo(bp[0]+bs,bp[1]-bs);g.lineTo(bp[0]-bs,bp[1]+bs);g.stroke();
label('TRAIN '+d.block,bp[0]+bs+6,bp[1]+4,C.red,1,1);}
// the end of the track, or the edge of the map
if(d.end){var ep=at(d.end.at),tn=last>0?tan(last):[0,-1],ec=d.end.edge?C.amber:C.red,hx=ep[0]+tn[0]*Math.max(6,S*0.5),hy=ep[1]+tn[1]*Math.max(6,S*0.5);
g.strokeStyle=ec;g.lineWidth=4;
if(d.end.edge){if(g.setLineDash)g.setLineDash([6,5]);g.lineWidth=2;g.beginPath();g.moveTo(hx-tn[1]*60,hy+tn[0]*60);g.lineTo(hx+tn[1]*60,hy-tn[0]*60);g.stroke();if(g.setLineDash)g.setLineDash([]);
g.fillStyle=ec;g.beginPath();g.moveTo(hx+tn[0]*12,hy+tn[1]*12);g.lineTo(hx-tn[1]*6+tn[0]*2,hy+tn[0]*6+tn[1]*2);g.lineTo(hx+tn[1]*6+tn[0]*2,hy-tn[0]*6+tn[1]*2);g.closePath();g.fill();
label(d.border?String(d.border.place).toUpperCase()+' '+borderWord(d.border):'EDGE '+d.end.at,hx+16,hy+(tn[1]<-0.5?-8:16),d.border?(d.border.state=='READY'?C.green:d.border.state=='CLOSED'?C.red:C.amber):ec,1,1);}
else{g.beginPath();g.moveTo(hx-tn[1]*10,hy+tn[0]*10);g.lineTo(hx+tn[1]*10,hy-tn[0]*10);g.stroke();
g.lineWidth=2;g.beginPath();g.moveTo(hx-tn[1]*10,hy+tn[0]*10);g.lineTo(hx-tn[1]*10-tn[0]*6,hy+tn[0]*10-tn[1]*6);g.moveTo(hx+tn[1]*10,hy-tn[0]*10);g.lineTo(hx+tn[1]*10-tn[0]*6,hy-tn[0]*10-tn[1]*6);g.stroke();
label('END '+d.end.at,hx+16,hy+4,ec,1,1);}}
if(stop>0&&last>0){var sl=at(Math.min(stop,last)),sx2=tan(Math.min(stop,last));
label('STOP '+num(stop)+(stop>last?' >':''),sl[0]-16,sl[1]+(Math.abs(sx2[1])>0.5?4:-14),stopC,-1,1);}
// the train
var tw=Math.max(7,Math.min(11,S*0.42)),tl=Math.max(16,Math.min(30,S*1.6)),o=pts[0];
g.fillStyle=C.hot;g.beginPath();g.moveTo(o[0],o[1]-tw);g.lineTo(o[0]+tw,o[1]+2);g.lineTo(o[0]+tw,o[1]+tl);g.lineTo(o[0]-tw,o[1]+tl);g.lineTo(o[0]-tw,o[1]+2);g.closePath();g.fill();
g.fillStyle=C.bg;g.fillRect(o[0]-tw+3,o[1]+5,tw*2-6,4);
if(last<1&&!d.end){g.fillStyle=C.amber;g.textAlign='center';g.font='13px '+FONT;g.fillText('NO TRACK AHEAD',o[0],o[1]-40);}
// the scope's own legends
g.font='10px '+FONT;g.textAlign='left';g.fillStyle=C.dim;g.fillText('TILES',6,12);
g.textAlign='right';g.fillText(d.reverser>0?'RUNNING FORWARD':'RUNNING BACKWARD',W-44,H-8);
// north
var nv=rot([0,1]),nx=W-22,ny=24;g.strokeStyle=C.ring;g.lineWidth=1;g.beginPath();g.arc(nx,ny,14,0,Math.PI*2);g.stroke();
g.fillStyle=C.fg;g.beginPath();g.moveTo(nx+nv[0]*12,ny-nv[1]*12);g.lineTo(nx-nv[1]*4-nv[0]*3,ny-nv[0]*4+nv[1]*3);g.lineTo(nx+nv[1]*4-nv[0]*3,ny+nv[0]*4+nv[1]*3);g.closePath();g.fill();
g.textAlign='center';g.fillStyle=C.dim;g.fillText('N',nx,ny+27);
}

// ---- STOP
function sname(t){return t.kind=='cars'?'CARS':t.kind=='end'?'TRACK ENDS':String(t.name||'').toUpperCase();}
function tname(t){var n=String(t.name||'').toUpperCase();return t.kind=='station'?'STATION '+n:n;}
function secs(s){s=Number(s);if(isNaN(s))return '<small>- -</small>';if(s<10)return num(s,1)+' <small>s</small>';if(s<100)return num(s)+' <small>s</small>';if(s>=3600)return '<small>OVER AN HOUR</small>';
var m=Math.floor(s/60),r=Math.round(s-m*60);if(r==60){m++;r=0;}return m+':'+(r<10?'0':'')+r+' <small>min</small>';}
function rate(n){return num(n,n%1?1:0)+(n==1?' tile':' tiles')+' a second';}
function pick(i){var ts=(R.d&&R.d.targets)||[];if(R.page=='STOP'&&i>=0&&i<ts.length&&ts[i].id!=R.d.target)go('target',ts[i].id);}
function stopPage(d){
var ts=d.targets||[],T=null,cur=-1,i,h='';
for(i=0;i<ts.length;i++)if(d.target!==undefined&&d.target!==null&&ts[i].id==d.target){T=ts[i];cur=i;}
var kind=T?T.kind:'',tiles=T?Number(d.tiles)||0:0,sp=Number(d.tps)||0,st=d.stop,moving=sp>0;
var noHold=!d.derailed&&moving&&(st===null||st===undefined),over=!!T&&moving&&!noHold&&st>tiles,hand=T&&moving&&!noHold?tiles-st:null;
// the tiles left, large
var where=kind=='cars'?'BUFFERS':kind=='station'?'THE BOARD':'THE END';
$('s_name').innerHTML=T?esc(tname(T)):'';
$('s_big').innerHTML=d.derailed||!T?'- -':num(tiles);
$('s_big').className=d.derailed||!T?'none':over||noHold?'bad':!moving&&tiles==0?'ok':'';
$('s_unit').innerHTML=d.derailed?'OFF THE RAILS':!T?'NOTHING TO STOP AT':(tiles==1?'TILE':'TILES')+' TO '+where;
h=cell('TIME',d.derailed||!T?'<small>- -</small>':!moving?'<small>STANDING</small>':d.eta===null||d.eta===undefined?'<small>- -</small>':secs(d.eta),'','wide');
h+=cell('STOPS IN',d.derailed?'<small>- -</small>':noHold?'<small>WILL NOT HOLD</small>':st>0?num(st,st<10?1:0)+' <small>tiles</small>':'<small>'+(moving?'- -':'STANDING')+'</small>',noHold||over?'bad':'','wide');
h+=cell('IN HAND',hand===null?'<small>- -</small>':hand<0?'<small>OVER BY</small> '+num(-hand,1):num(hand,hand<10?1:0)+' <small>tiles</small>',hand===null?'':hand<0?'bad':hand<1?'amb':'ok','wide');
$('s_side').innerHTML=h;
// the band: brake now, or the room there is
var a=$('s_alert'),ac='',al='',ar='';
if(d.derailed){ac='red';al='<b>DERAILED</b>';ar='off the rails';}
else if(!T){al=moving?'RUNNING':'STANDING';ar='no stop chosen';}
else if(noHold){ac='red';al='<b>WILL NOT HOLD</b>';ar=d.braking?'sand the rails':'brake and sand';}
else if(d.brake_now&&!d.braking){ac='red';al='<b>BRAKE NOW</b>';ar=over?'overruns by '+num(st-tiles,1)+' tiles':'or she overruns';}
else if(d.brake_now&&over){ac='red';al='<b>OVERRUNNING</b>';ar='by '+num(st-tiles,1)+' tiles';}
else if(d.brake_now){ac='amber';al='<b>BRAKE ON</b>';ar='stopping at the mark';}
else if(!moving){ac=tiles==0?'green':'';al=tiles==0?'<b>AT THE MARK</b>':'STANDING';ar=tiles==0?'standing':num(tiles)+(tiles==1?' tile':' tiles')+' short';}
else{al=d.braking?'BRAKE ON':'ROOM TO STOP';ar=num(hand,hand<10?1:0)+' tiles in hand';}
a.className=ac;a.innerHTML='<span>'+al+'</span><span>'+ar+'</span>';
// how fast the gap closes, against what the buffers bear
var buf=Number(d.buffer_tps)||0,cpl=Number(d.couple_tps)||0,auto=kind=='cars'&&d.coupler=='auto',lim=(kind=='cars'||kind=='end')&&buf>0,cl=T?Number(d.closing)||0:sp;
var full=Math.max(1,buf,cpl)*2,fast=lim&&cl>buf,share=Math.max(0,Math.min(1,cl/full));
$('s_kmh').innerHTML=num(d.speed)+' km/h';
h='<div class="gr"><span class="k">CLOSING SPEED</span><span class="v'+(fast?' bad':'')+'">'+num(cl,2)+' <small>tiles/s</small></span></div>';
h+='<div class="bar"><i style="width:'+(share*100)+'%;background:'+(fast?C.red:lim&&cl>0?C.green:C.fg)+'"></i>';
if(lim)h+='<b style="left:'+(buf/full*100)+'%"></b>';
if(auto&&cpl>0)h+='<b class="g2" style="left:'+(cpl/full*100)+'%"></b>';
h+='</div><div class="sx"><span class="dim" style="left:0">0</span>';
if(lim)h+='<span class="bad" style="left:'+(buf/full*100)+'%;margin-left:-3px">'+num(buf,buf%1?1:0)+'</span>';
if(auto&&cpl>0)h+='<span class="ok" style="left:'+(cpl/full*100)+'%;margin-left:-9px">'+num(cpl,cpl%1?1:0)+'</span>';
h+='<span class="dim" style="right:0">'+num(full,full%1?1:0)+'</span></div>';
h+='<div id="s_note">'+(d.derailed||!T?'&nbsp;':kind=='station'?'No buffers to meet: bring her to a stand by the board.':kind=='end'?'Come up to the end of the track under '+rate(buf)+'.':auto?'Buffer up under '+rate(buf)+'; the couplers lock up to '+num(cpl,cpl%1?1:0)+'.':'Buffer up under '+rate(buf)+', or the cars are struck.')+'</div>';
$('s_close').innerHTML=h;
// a lamp for each thing the stop asks for
var ls=d.lamps||[],all=ls.length>0,first=-1;
for(i=0;i<ls.length;i++)if(!ls[i][1]){all=false;if(first<0)first=i;}
h='';for(i=0;i<ls.length;i++)h+=lampH(esc(ls[i][0]),ls[i][1]?(all?'green':'lit'):i==first?'next':'');
$('s_lamps').innerHTML=h||lampH(d.derailed?'DERAILED':'NO STOP',d.derailed?'red':'');
$('s_ready').innerHTML=all?'READY':'';
var ready=kind=='cars'?(d.coupler=='auto'?'Ready: ease her on and the couplers will lock.':'Ready: ease her on to buffer up, then couple by hand.'):kind=='station'?'Standing at the board.':'Ready: slow enough, and the brake will hold her short of the end.';
$('s_fault').innerHTML=d.derailed?'<span class="bad">She is off the rails.</span>':all?'<span class="ok">'+ready+'</span>':esc(d.fault||'');
h='';
if(kind=='cars'){var hb=Number(d.their_handbrakes)||0;
h=cell('COUPLER',d.coupler=='auto'?'AUTOMATIC':'BY HAND',d.coupler=='auto'?'ok':'amb','odd')+cell('THEIR BRAKES',hb?hb+' <small>ON</small>':'OFF',hb?'':'amb','even');}
$('s_cars').innerHTML=h;
// how she is set
var th=Number(d.throttle)||0;
$('s_rev').innerHTML='<span class="big'+(d.reverser>0?' lit':'')+'">F</span><span class="big'+(d.reverser>0?'':' amber')+'">R</span> <span class="k">'+(th?'NOTCH '+th:'SHUT')+'</span>';
$('s_brake').innerHTML='<span class="k">BRAKE</span> <span class="big'+(d.braking?' red':'')+'" style="margin:0 0 0 4px">'+(d.braking?'ON':'OFF')+'</span>';
// the same keys as DRIVE
var cs=d.controls||[],names={all:'ALL TO HAND',driver:'DRIVER\'S STAND',fire:'FIREBOX DOOR',fireman:'FIREMAN\'S SIDE'},any=false;
$('s_st').innerHTML=typeof d.stand=='string'&&cs.length?(names[d.stand]||esc(d.stand).toUpperCase()):'';
h='';for(i=0;i<cs.length;i++){var key=keyOf(cs[i]),cls=cs[i]=='Brake'?'stop'+(d.braking?' on':(d.brake_now||noHold)?' now':''):(cs[i]=='Sand the rails'&&d.sanding)?'on':'';if(key)any=true;
h+='<button id="sb'+i+'" class="'+cls+'" onclick="ctl('+i+')" title="'+esc(cs[i])+'">'+(key?'<u>'+key+'</u>':'')+esc(cs[i])+'</button>';}
$('sctl').innerHTML=h||'<div class="watch">Watching only - the controls are at the driver\'s stand</div>';
$('skhelp').innerHTML=any?'Keys work while this window has the focus. W S or up down: regulator. Space: brake.':'';
// what there is to stop at
var room=Math.max(2,Math.floor(($('s_targets').clientHeight-8)/32)),show=[],tag={cars:'CARS',station:'BOARD',end:'END'};
for(i=0;i<ts.length;i++)show.push(i);
var more=show.length-room;if(more>0){show=show.slice(0,room-1);if(cur>=room-1){show[room-2]=cur;}}
h='';for(i=0;i<show.length;i++){var t=ts[show[i]];h+='<div class="tg'+(show[i]==cur?' on':'')+'" onclick="pick('+show[i]+')" title="'+esc(tname(t))+'"><span class="tk">'+(tag[t.kind]||'')+'</span><span class="tn">'+esc(String(t.name||'')).toUpperCase()+'</span><span class="ta">'+num(t.at)+'</span></div>';}
if(more>0)h+='<div class="tg more"><span class="tn">'+(more+1)+' more beyond</span></div>';
$('s_targets').innerHTML=h||'<div class="dim" style="padding:4px 2px;line-height:16px">'+(d.derailed?'She is off the rails.':esc(d.fault||'Nothing to stop at.'))+'</div>';
strip(d,T,tiles,st,moving,over,noHold);
}
function strip(d,T,tiles,st,moving,over,noHold){
var box=$('stripbox'),cv=$('strip'),W=box.clientWidth,H=box.clientHeight,i,v;
if(W<50||H<50)return;
if(cv.width!=W||cv.height!=H){cv.width=W;cv.height=H;}
var g=cv.getContext('2d');g.setTransform(1,0,0,1,0,0);g.fillStyle=C.bg;g.fillRect(0,0,W,H);
g.lineJoin='miter';g.lineCap='butt';g.textBaseline='alphabetic';
if(d.derailed){$('s_scale').innerHTML='';g.fillStyle=C.red;g.textAlign='center';g.font='bold 30px '+FONT;g.fillText('DERAILED',W/2,H/2);
g.font='11px '+FONT;g.fillStyle=C.amber;g.fillText('Nothing ahead is read.',W/2,H/2+24);
g.strokeStyle=C.red;g.lineWidth=3;g.strokeRect(14,H/2-44,W-28,84);return;}
var ts=d.targets||[],need=T?tiles:10,sc=[5,10,20,40],scale=40;
if(T&&moving&&st>0)need=Math.max(need,Math.min(st,tiles*2+2));
for(i=0;i<sc.length;i++)if(need<=sc[i]){scale=sc[i];break;}
$('s_scale').innerHTML=scale+' tiles';
var pt=50,pb=62,cx=66,lx=cx+30,S=(H-pt-pb)/scale,y0=H-pb,kind=T?T.kind:'';
function Y(n){return y0-n*S;}
function fit(text,max){text=String(text);while(text.length>3&&g.measureText(text).width>max)text=text.slice(0,-3)+'..';return text;}
function tagAt(text,x,y,col,bold){g.font=(bold?'bold ':'')+'11px '+FONT;text=fit(text,W-x-8);var w=g.measureText(text).width+6;
g.fillStyle='rgba(3,7,10,0.86)';g.fillRect(x-3,y-10,w,13);g.fillStyle=col;g.textAlign='left';g.fillText(text,x,y);}
// the tiles up the strip
var step=scale<=5?1:scale<=10?2:scale<=20?5:10;
g.font='10px '+FONT;g.textAlign='right';g.lineWidth=1;
for(v=0;v<=scale;v+=step){var gy=Math.round(Y(v))+0.5;g.strokeStyle=C.grid;g.beginPath();g.moveTo(34,gy);g.lineTo(W-6,gy);g.stroke();g.fillStyle=C.dim;g.fillText(String(v),28,gy+3);}
g.strokeStyle=C.ring;g.beginPath();g.moveTo(33.5,14);g.lineTo(33.5,H-10);g.stroke();
// the rails: on past a board, no further than cars or the end of the track
var yt=T?Y(tiles):0,ytop=T&&kind!='station'?yt:14,ybot=H-20;
g.fillStyle=C.bed;g.fillRect(cx-11,ytop,22,ybot-ytop);
if(S>=7){g.strokeStyle=C.ring;g.lineWidth=2;for(v=-1;v<=scale+6;v++){var sy=Math.round(Y(v+0.5));if(sy<ytop+2||sy>ybot-2)continue;g.beginPath();g.moveTo(cx-11,sy);g.lineTo(cx+11,sy);g.stroke();}}
g.strokeStyle=C.mid;g.lineWidth=2;g.beginPath();g.moveTo(cx-6,ytop);g.lineTo(cx-6,ybot);g.moveTo(cx+6,ytop);g.lineTo(cx+6,ybot);g.stroke();
// the other places to stop at
for(i=0;i<ts.length;i++){if(ts[i]===T||ts[i].at>scale)continue;var oy=Math.round(Y(ts[i].at))+0.5;
if(T&&Math.abs(oy-yt)<16)continue;
g.strokeStyle=C.dim;g.lineWidth=1;if(g.setLineDash)g.setLineDash([3,3]);g.beginPath();g.moveTo(cx-18,oy);g.lineTo(cx+22,oy);g.stroke();if(g.setLineDash)g.setLineDash([]);
tagAt(sname(ts[i])+' '+num(ts[i].at),lx,oy+4,C.dim);}
// what the brake needs, drawn up from the train
var stopC=noHold||over?C.red:C.hot,by=null;
if(moving&&(noHold||st>0)){var sn=noHold?scale+1:st,off=sn>scale,ye=off?20:Y(sn);
g.strokeStyle=stopC;g.globalAlpha=0.9;g.lineWidth=5;g.beginPath();g.moveTo(cx,y0);g.lineTo(cx,ye);g.stroke();g.globalAlpha=1;
if(off){g.fillStyle=stopC;g.beginPath();g.moveTo(cx,10);g.lineTo(cx-8,22);g.lineTo(cx+8,22);g.closePath();g.fill();}
else{g.lineWidth=3;g.beginPath();g.moveTo(cx-13,ye);g.lineTo(cx+13,ye);g.stroke();}
by=off?26:ye+4;}
// the stop itself
if(T){var hot=C.amber;
if(kind=='cars'){var ch=Math.max(18,Math.min(40,S-4)),cy=yt-3-ch,n;
for(n=0;n<2;n++){if(cy<8)break;g.fillStyle=C.bg;g.strokeStyle=C.red;g.lineWidth=2;g.fillRect(cx-11,cy,22,ch);g.strokeRect(cx-11,cy,22,ch);
g.beginPath();g.moveTo(cx-11,cy);g.lineTo(cx+11,cy+ch);g.moveTo(cx+11,cy);g.lineTo(cx-11,cy+ch);g.stroke();cy-=ch+4;}}
else if(kind=='end'){g.strokeStyle=C.red;g.lineWidth=4;g.beginPath();g.moveTo(cx-14,yt-5);g.lineTo(cx+14,yt-5);g.stroke();
g.lineWidth=2;g.beginPath();g.moveTo(cx-13,yt-5);g.lineTo(cx-13,yt-13);g.moveTo(cx+13,yt-5);g.lineTo(cx+13,yt-13);g.stroke();}
else{g.fillStyle=C.bg;g.strokeStyle=C.hot;g.lineWidth=1.5;g.fillRect(cx+26,yt-22,16,11);g.strokeRect(cx+26,yt-22,16,11);g.beginPath();g.moveTo(cx+30,yt-16.5);g.lineTo(cx+38,yt-16.5);g.moveTo(cx+34,yt-11);g.lineTo(cx+34,yt);g.stroke();}
g.strokeStyle=hot;g.lineWidth=3;g.beginPath();g.moveTo(cx-22,yt);g.lineTo(cx+22,yt);g.stroke();
g.fillStyle=hot;g.beginPath();g.moveTo(cx-22,yt);g.lineTo(cx-30,yt-5);g.lineTo(cx-30,yt+5);g.closePath();g.fill();
var ty=kind=='station'?yt+15:yt+4;
tagAt(sname(T),lx,ty,hot,1);
if(by!==null&&Math.abs(by-ty)<15)by=by>=ty&&by<y0-6?ty+15:ty-15;}
else{tagAt('NO STOP',lx,pt+18,C.amber,1);tagAt('in sight',lx,pt+33,C.dim);}
if(by!==null)tagAt(noHold?'WILL NOT HOLD':'BRAKE '+num(st,st<10?1:0)+(st>scale?' >':''),lx,by,stopC,1);
// the train, her nose on the tile count
var tw=9,tl=28;
g.fillStyle=C.hot;g.beginPath();g.moveTo(cx,y0);g.lineTo(cx+tw,y0+tw+2);g.lineTo(cx+tw,y0+tw+tl);g.lineTo(cx-tw,y0+tw+tl);g.lineTo(cx-tw,y0+tw+2);g.closePath();g.fill();
g.fillStyle=C.bg;g.fillRect(cx-tw+3,y0+tw+5,tw*2-6,4);
g.font='10px '+FONT;g.textAlign='left';g.fillStyle=C.dim;g.fillText('TILES',6,12);
g.textAlign='right';g.fillText(d.reverser>0?'RUNNING FORWARD':'RUNNING BACKWARD',W-8,H-7);
}
// ---- the aircraft's pages: FLIGHT, ILS and AUTO
var FKEYS=[[87,'throttle_up'],[38,'throttle_up'],[83,'throttle_down'],[40,'throttle_down'],[65,'left'],[37,'left'],[68,'right'],[39,'right'],[81,'climb'],[33,'climb'],[69,'descend'],[34,'descend']];
function dirv(w){w=String(w||'').toUpperCase();return w=='NORTH'?[0,1]:w=='SOUTH'?[0,-1]:w=='EAST'?[1,0]:w=='WEST'?[-1,0]:null;}
function clock(s){s=Math.max(0,Math.round(Number(s)||0));if(s>=6000)return '<small>OVER</small> 99 <small>min</small>';var m=Math.floor(s/60),r=s%60;return m+':'+(r<10?'0':'')+r+' <small>min</small>';}
function fig(n){n=Number(n)||0;return num(n,n%1?1:0);}
function key(id,label,k,act,on,cls){return '<button id="'+id+'" class="'+(cls||'')+(on?'':' dis')+'"'+(on?' onclick="'+act+'"':'')+'>'+(k?'<u>'+k+'</u>':'')+label+'</button>';}
function watching(d){return d.pilot?'':'<div class="watch">WATCHING - only the pilot works the controls</div>';}
function canvasIn(box,cv){
var W=box.clientWidth,H=box.clientHeight;if(W<50||H<50)return null;
if(cv.width!=W||cv.height!=H){cv.width=W;cv.height=H;}
var g=cv.getContext('2d');g.setTransform(1,0,0,1,0,0);g.globalAlpha=1;if(g.setLineDash)g.setLineDash([]);
g.fillStyle=C.bg;g.fillRect(0,0,W,H);g.lineJoin='miter';g.lineCap='butt';g.textBaseline='alphabetic';return g;
}
function dart(g,x,y,v,s,col){
var fx=v[0],fy=-v[1],qx=-fy,qy=fx;
g.fillStyle=col;g.strokeStyle=C.bg;g.lineWidth=2;g.beginPath();g.moveTo(x+fx*s*1.5,y+fy*s*1.5);g.lineTo(x-fx*s+qx*s,y-fy*s+qy*s);g.lineTo(x-fx*s*0.4,y-fy*s*0.4);g.lineTo(x-fx*s-qx*s,y-fy*s-qy*s);g.closePath();g.stroke();g.fill();
}
function warnsH(ws){
var i,h='';
for(i=0;i<ws.length;i++){var wc=colour(ws[i][1],'#ffc040');h+='<div class="w" style="color:'+wc+';border-left-color:'+wc+'" title="'+esc(ws[i][0])+'">'+esc(ws[i][0])+'</div>';}
return h||'<div class="w ok" style="border-left-color:#7be495">ALL IN ORDER</div>';
}

// ---- FLIGHT
function fly(name){if(R.page=='FLIGHT'&&R.d&&R.d.pilot)go('control',name);}
function flight(d){
var h='',i,up=!!d.airborne,heli=!!d.heli,p=!!d.pilot,gear=Number(d.gear)||0,top=Math.max(1,Number(d.top)||0,gear),stall=Number(d.stall)||0,land=Number(d.land)||0;
var st=String(d.state||''),alt=Number(d.alt)||0,clr=Number(d.clear)||0,ter=d.terrain===undefined||d.terrain===null?null:Number(d.terrain);
tape(d);
$('f_clr').innerHTML=up?'CLEAR '+num(clr):'ON THE GROUND';
h=cell('HEIGHT',num(alt),'','odd')+cell('TARGET',num(d.target),up&&Number(d.target)!=alt?'amb':'','even');
h+=cell('GROUND',num(d.ground),'','odd')+cell('CLEAR',up?num(clr):'<small>- -</small>',up&&clr<=1?'bad':up&&clr<=2?'amb':'','even');
h+=cell('AHEAD',ter===null?'<small>- -</small>':num(ter),ter!==null&&ter>=alt?'bad':'','odd')+cell('CEILING',num(d.ceiling),up&&alt>=Number(d.ceiling)?'amb':'','even');
$('f_hts').innerHTML=h;
// the state she flies in, and who flies her
$('f_state').className='an '+(st=='HIGH'||st=='LOW'?'cyan':st=='TAKEOFF'?'amber':st=='TAXI'?'':'off');
$('f_state').innerHTML='FLIGHT STATE<b>'+(esc(st)||'- -')+'</b>';
$('f_auto').className='an r '+(d.auto?'green':'off');
$('f_auto').innerHTML='AUTOPILOT<b>'+(d.auto?esc(d.auto):'OFF')+'</b>';
// heading
rose(d.heading);
$('f_rwy').innerHTML='RUNWAY NUMBER '+esc(d.hdg_rwy||'- -');
$('f_hw').innerHTML=esc(d.heading||'- -');
$('f_hc').innerHTML=cell('AS A RUNWAY',esc(d.hdg_rwy||'- -'),'','wide')+cell('THRUST',d.reverse?'REVERSE':'FORWARD',d.reverse?'amb':'','wide');
// throttle against the stall and the landing gears
$('f_gear').innerHTML=gear?'GEAR '+gear+' OF '+top:'IDLE';
var low=up&&gear<stall;h='';
for(i=0;i<=top;i++)h+='<div class="nt'+(i==0?' zero':'')+(i==top?' last':'')+(i<stall?' fst':'')+(i>0&&i<=land?' fld':'')+(low?' low':'')+(i<=gear&&(i>0||gear==0)?' lit':'')+'">'+(i==0?'IDLE':i)+'</div>';
$('f_notches').innerHTML=h;
$('f_marks').innerHTML='<span class="bad">'+(stall>0?'STALLS UNDER '+stall:'')+'</span><span class="ok">LANDS AT '+land+' OR UNDER</span>';
$('f_spd').innerHTML='<div class="ft"><span class="k">THROTTLE</span><b'+(low?' class="bad"':up&&gear>land?'':up?' class="ok"':'')+'>'+gear+' <small>OF '+top+(d.reverse?' REVERSE':'')+'</small></b></div><div class="ft r"><span class="k">GROUND SPEED</span><b>'+num(d.tps,1)+' <small>tiles/s</small></b></div>';
// engine and fuel
var tank=Number(d.tank)||0,fuel=Number(d.fuel)||0,share=tank>0?fuel/tank:0,en=d.endurance;
$('f_eng').innerHTML=tank>0?pct(share)+' %':'';
h=bar('FUEL',share,num(fuel,fuel<100&&fuel%1?1:0)+' <small>/ '+fig(tank)+' units</small>',[[0.2,0]],0.2);
h+='<div class="fts" style="margin-top:0"><div class="ft"><span class="k">ENDURANCE</span><b'+(en!==null&&en!==undefined&&en<60?' class="bad"':'')+'>'+(en===null||en===undefined?'<small>'+(up?'ENGINE OFF':'ON THE GROUND')+'</small>':clock(en))+'</b></div>';
h+='<div class="ft r"><span class="k">ENGINE</span><b class="'+(d.engine?'ok':up?'bad':'dim')+'">'+(d.engine?'RUNNING':'OFF')+'</b></div></div>';
$('f_fuel').innerHTML=h;
// every warning
var ws=d.warn||[];$('f_wn').innerHTML=ws.length?String(ws.length):'';
$('f_warns').innerHTML=warnsH(ws);
// the pilot's keys
h=key('fk_throttle_up','THROTTLE UP','W','fly(\'throttle_up\')',p,'wide');
h+=key('fk_left','TURN LEFT','A','fly(\'left\')',p)+key('fk_right','TURN RIGHT','D','fly(\'right\')',p);
h+=key('fk_throttle_down','THROTTLE DOWN','S','fly(\'throttle_down\')',p,'wide');
h+=key('fk_climb',up||heli?'CLIMB':'TAKEOFF','Q','fly(\'climb\')',p,!up&&st=='TAKEOFF'?'on':'')+key('fk_descend','DESCEND','E','fly(\'descend\')',p);
$('f_ctl').innerHTML=h;$('f_who').innerHTML=p?'PILOT':'WATCHING';$('f_note').innerHTML=watching(d);
$('f_help').innerHTML=p?'Keys work while this window has the focus. W S or up down: throttle. A D or left right: turn. Q E or PageUp PageDown: '+(up||heli?'climb':'takeoff')+' and descend.':'';
}
function rose(word){
var cv=$('f_rose'),g=cv.getContext('2d'),W=cv.width,cx=W/2,cy=W/2,r=36,v=dirv(word),i,names=[['N',0,1],['E',1,0],['S',0,-1],['W',-1,0]];
g.setTransform(1,0,0,1,0,0);g.clearRect(0,0,W,W);
g.strokeStyle=C.ring;g.lineWidth=2;g.beginPath();g.arc(cx,cy,r,0,Math.PI*2);g.stroke();
g.font='11px '+FONT;g.textAlign='center';g.textBaseline='middle';
for(i=0;i<8;i++){var a=i*Math.PI/4,m=i%2==0;g.strokeStyle=m?C.fg:C.dim;g.lineWidth=m?2:1;g.beginPath();g.moveTo(cx+Math.sin(a)*(r-1),cy-Math.cos(a)*(r-1));g.lineTo(cx+Math.sin(a)*(r-(m?7:4)),cy-Math.cos(a)*(r-(m?7:4)));g.stroke();}
for(i=0;i<4;i++){var on=v&&v[0]==names[i][1]&&v[1]==names[i][2];g.fillStyle=on?C.amber:C.dim;g.font=(on?'bold ':'')+'11px '+FONT;g.fillText(names[i][0],cx+names[i][1]*(r+10),cy-names[i][2]*(r+10));}
if(v)dart(g,cx,cy,v,13,C.hot);else{g.fillStyle=C.dim;g.fillText('?',cx,cy);}
}
function tape(d){
var box=$('f_tapebox'),cv=$('f_tape'),g=canvasIn(box,cv);if(!g)return;
var W=cv.width,H=cv.height,up=!!d.airborne,alt=Number(d.alt)||0,tgt=Number(d.target)||0,gnd=Number(d.ground)||0,ceil=Number(d.ceiling)||0,ter=d.terrain===undefined||d.terrain===null?null:Number(d.terrain),v;
var top=Math.max(20,ceil,alt,tgt,ter||0),pt=22,pb=22,ax=40,x1=W-8,S=(H-pt-pb)/top,hw=58;
function Y(n){return Math.round(H-pb-n*S)+0.5;}
// over her ceiling
if(ceil>0&&ceil<top){g.fillStyle='rgba(255,93,74,0.10)';g.fillRect(ax+1,pt,x1-ax-1,Y(ceil)-pt);}
// the ground under her, and the highest ground ahead beside it
g.fillStyle=C.bed;g.fillRect(ax+1,Y(gnd),x1-ax-1,Y(0)-Y(gnd)+4);
if(ter!==null&&ter>gnd){var tc=ter>=alt?C.red:C.amber;g.fillStyle=ter>=alt?'rgba(255,93,74,0.22)':'rgba(255,181,61,0.14)';g.fillRect(x1-hw,Y(ter),hw,Y(gnd)-Y(ter));
g.strokeStyle=tc;g.lineWidth=2;g.beginPath();g.moveTo(x1-hw,Y(gnd));g.lineTo(x1-hw,Y(ter));g.lineTo(x1,Y(ter));g.stroke();
g.font='bold 10px '+FONT;g.textAlign='right';g.fillStyle=tc;g.fillText('AHEAD '+num(ter),x1-3,Y(ter)-5);}
g.strokeStyle=C.mid;g.lineWidth=2;g.beginPath();g.moveTo(ax+1,Y(gnd));g.lineTo(ter!==null&&ter>gnd?x1-hw:x1,Y(gnd));g.stroke();
g.font='10px '+FONT;g.textAlign='left';g.fillStyle=C.dim;
if(Y(0)-Y(gnd)>=15)g.fillText('GROUND '+num(gnd),ax+8,Y(0)-2);
// the ceiling
if(ceil>0){g.strokeStyle=C.red;g.lineWidth=1.5;if(g.setLineDash)g.setLineDash([6,4]);g.beginPath();g.moveTo(ax+1,Y(ceil));g.lineTo(x1,Y(ceil));g.stroke();if(g.setLineDash)g.setLineDash([]);
g.textAlign='right';g.fillStyle=C.red;g.fillText('CEILING '+num(ceil),x1-3,Y(ceil)-5);}
// the scale
g.strokeStyle=C.ring;g.lineWidth=1;g.beginPath();g.moveTo(ax+0.5,pt-8);g.lineTo(ax+0.5,H-pb+8);g.stroke();
g.textAlign='right';
for(v=0;v<=top;v++){var major=v%5==0,ty=Y(v);g.strokeStyle=major?C.fg:C.dim;g.lineWidth=major?2:1;g.beginPath();g.moveTo(ax-(major?9:5),ty);g.lineTo(ax,ty);g.stroke();
if(major){g.fillStyle=C.dim;g.fillText(String(v),ax-13,ty+3.5);}}
g.textAlign='left';g.fillStyle=C.dim;g.fillText('LEVELS',4,11);
if(!up){g.textAlign='center';g.fillStyle=C.dim;g.font='11px '+FONT;g.fillText('ON THE GROUND',ax+(x1-ax)/2,pt+(H-pt-pb)/2);}
// how far she clears the ground
var ya=Y(alt),bx=ax+104;
if(up&&alt>gnd&&Y(gnd)-ya>10){g.strokeStyle=C.dim;g.lineWidth=1;g.beginPath();g.moveTo(bx,ya);g.lineTo(bx,Y(gnd)-2);g.moveTo(bx-4,ya);g.lineTo(bx+4,ya);g.moveTo(bx-4,Y(gnd)-2);g.lineTo(bx+4,Y(gnd)-2);g.stroke();}
// the height she is set to hold
if(up){var yt=Y(tgt);g.strokeStyle=C.fg;g.fillStyle=C.bg;g.lineWidth=2;g.beginPath();g.moveTo(ax+2,yt);g.lineTo(ax+11,yt-6);g.lineTo(ax+11,yt+6);g.closePath();g.fill();g.stroke();
if(Math.abs(yt-ya)>=24&&tgt>gnd){g.font='bold 10px '+FONT;g.fillStyle=C.fg;g.textAlign='left';g.fillText('TARGET '+num(tgt),ax+16,yt+3.5);}}
// her own height
var col=up?C.hot:C.dim;g.fillStyle=col;g.beginPath();g.moveTo(ax+2,ya);g.lineTo(ax+14,ya-15);g.lineTo(ax+86,ya-15);g.lineTo(ax+86,ya+15);g.lineTo(ax+14,ya+15);g.closePath();g.fill();
g.fillStyle=C.bg;g.font='bold 24px '+FONT;g.textAlign='center';g.fillText(num(alt),ax+50,ya+8.5);
}

// ---- ILS
function atune(i){var as=(R.d&&R.d.approaches)||[];if(R.page=='ILS'&&R.d.pilot&&i>=0&&i<as.length&&as[i].key!=R.d.tuned)go('tune',as[i].key);}
function acall(i){var cs=(R.d&&R.d.calls)||[];if(R.page=='ILS'&&R.d.pilot&&i>=0&&i<cs.length)go('call',cs[i][1]);}
function ils(d){
var i,h='',p=!!d.pilot,tuned=d.tuned!==undefined&&d.tuned!==null,sig=tuned&&!!d.signal,gs=sig&&!!d.gs,as=d.approaches||[],cs=d.calls||[],cur=-1;
for(i=0;i<as.length;i++)if(tuned&&as[i].key==d.tuned)cur=i;
var name=tuned?String(d.name||(cur>=0?as[cur].name:'')||''):'',ld=Number(d.loc_dev)||0,gd=Number(d.gs_dev)||0;
$('i_sig').innerHTML=!tuned?'RECEIVER OFF':!sig?'NO SIGNAL':gs?'COURSE AND GLIDE PATH':'COURSE ONLY';
xpointer(d,tuned,sig,gs,ld,gd);
// approach mode's lamps and the markers
$('i_ga').innerHTML=d.go_arounds?num(d.go_arounds)+(d.go_arounds==1?' GO-AROUND':' GO-AROUNDS'):'';
$('i_mode').innerHTML=lampH('ARMED',d.coupled?'lit':'')+lampH('LOC',d.captured?'green':'')+lampH('GS',d.gs_captured?'green':'')+lampH('FLARE',d.flare?'amber':'')+lampH('SLOW',d.slow?'green':'');
$('i_mk').innerHTML=lampH('OM OUTER',d.marker>=1?'lit':'')+lampH('MM MIDDLE',d.marker==2?'amber':'');
h=cell('GO-AROUNDS',num(d.go_arounds||0),d.go_arounds?'amb':'','wide')+cell('LANDING THROTTLE','GEAR '+num(d.land_gear)+' <small>OR UNDER</small>',d.slow?'ok':'amb','wide');
h+=cell('FLIGHT PLAN',d.plan?'SET':'<small>NONE</small>',d.plan?'ok':'','wide');
$('i_slow').innerHTML=h;
// the tuned approach
$('i_land').innerHTML=tuned?'LAND HEADING '+esc(d.land||'- -'):'';
$('i_name').innerHTML=tuned?esc(name):'<span class="dim">NONE TUNED</span>';
h=cell(tuned&&!d.has_gs?'ALONG THE BEAM':'TO TOUCHDOWN',sig?num(d.dist)+' <small>tiles</small>':'<small>- -</small>','','wide');
h+=cell('GLIDE PATH',gs?num(d.gs_path):'<small>'+(tuned&&!d.has_gs?'NONE HERE':'- -')+'</small>','','wide');
h+=cell('HEIGHT',d.airborne?num(d.alt):'<small>ON THE GROUND</small>',gs&&gd!=0?'amb':gs?'ok':'','wide');
h+=cell('HEADING',esc(d.heading||'- -'),sig&&!d.heading_ok?'amb':sig?'ok':'','wide');
$('i_figs').innerHTML=h;
var b=$('i_band'),bc='off',bt='NOT TUNED',bs=as.length?'Click an approach to tune it.':'No approach to be had here.';
if(tuned&&!sig){bc='amber';bt='NO SIGNAL';bs=cur>=0&&!as[cur].lit?'Its localizer is dark.':'Fly into the beam over the approach.';}
else if(sig&&!d.heading_ok){bc='amber';bt='TURN TO RUNWAY';bs='Land heading '+String(d.land||'').toLowerCase()+'.';}
else if(sig&&d.flare){bc='green';bt='FLARE';bs='Landing.';}
else if(sig){bc='green';bt='ON COURSE';bs=!gs?(d.has_gs?'No glide path yet.':'Course only: no glide path here.'):gd>0?fig(gd)+' above the glide path: descend.':gd<0?fig(-gd)+' below the glide path: climb.':'On the glide path.';}
b.className='an '+bc;b.innerHTML='<b>'+bt+'</b>'+esc(bs);
// the receiver's keys
h='';
if(d.fixed)h+=key('ik_appr',d.coupled?'DISC':'APPR','','go(\'approach\')',p,d.coupled?'on':'');
h+=key('ik_off','ILS OFF','','go(\'ils_off\')',p&&(tuned||!!d.plan),d.fixed?'':'wide');
for(i=0;i<cs.length&&i<4;i++)h+='<button id="ic'+i+'" class="wide tall'+(p?'':' dis')+'"'+(p?' onclick="acall('+i+')"':'')+' title="'+esc(cs[i][0])+'">SEND WORD<small>'+esc(cs[i][0])+'</small></button>';
$('i_ctl').innerHTML=h;$('i_who').innerHTML=p?'PILOT':'WATCHING';$('i_note').innerHTML=watching(d);
var e=d.edge;
$('i_edge').style.display=e?'block':'none';
$('i_edge').innerHTML=e?'<span class="k">EDGE AHEAD &middot; '+num(e.tiles)+' TILES</span><span class="v '+(e.state=='READY'?'ok':e.state=='CLOSED'?'bad':'amb')+'" title="'+esc(e.place)+'">'+esc(e.place).toUpperCase()+' &middot; '+esc(borderWord(e))+'</span>':'';
// what she can tune, nearest first
var room=Math.max(2,Math.floor(($('i_list').clientHeight-8)/32)),show=[];
for(i=0;i<as.length;i++)show.push(i);
var more=show.length-room;if(more>0){show=show.slice(0,room-1);if(cur>=room-1)show[room-2]=cur;}
h='';for(i=0;i<show.length;i++){var a=as[show[i]];h+='<div class="tg'+(show[i]==cur?' on':'')+(a.lit?'':' dark')+(p?'':' ro')+'"'+(p?' onclick="atune('+show[i]+')"':'')+' title="'+esc(a.name)+'"><span class="tk">'+esc(a.land||'')+'</span><span class="tn">'+esc(a.name)+'</span><span class="tw">'+(a.lit?(a.gs?'GS':'LOC'):'DARK')+'</span><span class="ta">'+num(a.dist)+'</span></div>';}
if(more>0)h+='<div class="tg more"><span class="tn">'+(more+1)+' more beyond</span></div>';
$('i_list').innerHTML=h||'<div class="dim" style="padding:4px 2px;line-height:16px">No approach is to be had in this land.</div>';
}
function xpointer(d,tuned,sig,gs,ld,gd){
var box=$('i_xpbox'),cv=$('i_xp'),g=canvasIn(box,cv);if(!g)return;
var W=cv.width,H=cv.height,cx=Math.round(W/2),cy=Math.round(H/2),r=Math.min(W,H)/2-10,f=r*0.76,i;
function flag(t,x,y){g.font='bold 12px '+FONT;var w=g.measureText(t).width+12;g.fillStyle=C.red;g.fillRect(x-w/2,y-9,w,18);g.fillStyle=C.bg;g.textAlign='center';g.fillText(t,x,y+4);}
// the face: a dot a tile off the centreline, a dot a level off the path
g.fillStyle='#050d12';g.beginPath();g.arc(cx,cy,r,0,Math.PI*2);g.fill();
g.strokeStyle=C.ring;g.lineWidth=2;g.beginPath();g.arc(cx,cy,r,0,Math.PI*2);g.stroke();
g.strokeStyle=C.grid;g.lineWidth=1;g.beginPath();g.moveTo(cx-f,cy+0.5);g.lineTo(cx+f,cy+0.5);g.moveTo(cx+0.5,cy-f);g.lineTo(cx+0.5,cy+f);g.stroke();
g.strokeStyle=C.dim;g.lineWidth=1.5;
for(i=-5;i<=5;i++){if(!i)continue;g.beginPath();g.arc(cx+i*f/5,cy,3,0,Math.PI*2);g.stroke();}
for(i=-4;i<=4;i++){if(!i)continue;g.beginPath();g.arc(cx,cy+i*f/4,3,0,Math.PI*2);g.stroke();}
// the needles: where the path and the beam lie from her
if(gs){var ys=cy+Math.max(-1,Math.min(1,gd/4))*f;g.strokeStyle=Math.abs(gd)>=4?C.amber:C.hot;g.lineWidth=3;g.beginPath();g.moveTo(cx-f-8,ys);g.lineTo(cx+f+8,ys);g.stroke();}
if(sig){var xs=cx-Math.max(-1,Math.min(1,ld/5))*f;g.strokeStyle=Math.abs(ld)>=5?C.amber:C.hot;g.lineWidth=3;g.beginPath();g.moveTo(xs,cy-f-8);g.lineTo(xs,cy+f+8);g.stroke();}
// her own mark
g.strokeStyle=C.amber;g.lineWidth=3;g.beginPath();g.moveTo(cx-26,cy);g.lineTo(cx-9,cy);g.moveTo(cx+9,cy);g.lineTo(cx+26,cy);g.moveTo(cx,cy-9);g.lineTo(cx,cy-16);g.stroke();
g.lineWidth=2;g.beginPath();g.arc(cx,cy,6,0,Math.PI*2);g.stroke();
if(!sig)flag('LOC',cx,cy-f*0.62);
if(!gs)flag('GS',cx+f*0.62,cy);
if(!tuned){g.font='12px '+FONT;g.fillStyle='#050d12';g.fillRect(cx-70,cy+f*0.62-12,140,17);g.fillStyle=C.amber;g.textAlign='center';g.fillText('NO APPROACH TUNED',cx,cy+f*0.62);}
// what the needles say, in the corners
g.font='10px '+FONT;g.fillStyle=C.dim;g.textAlign='left';g.fillText('LOCALIZER',6,13);g.textAlign='right';g.fillText('GLIDE PATH',W-6,13);
g.font='bold 11px '+FONT;
g.textAlign='left';g.fillStyle=sig?(ld?C.amber:C.green):C.dim;g.fillText(sig?(ld?fig(Math.abs(ld))+(ld>0?' RIGHT':' LEFT'):'CENTRE'):'- -',6,27);
g.textAlign='right';g.fillStyle=gs?(gd?C.amber:C.green):C.dim;g.fillText(gs?(gd?fig(Math.abs(gd))+(gd>0?' HIGH':' LOW'):'ON PATH'):'- -',W-6,27);
g.fillStyle=C.amber;
if(sig&&ld){g.textAlign='left';g.fillText(ld>0?'FLY LEFT':'FLY RIGHT',6,H-8);}
if(gs&&gd){g.textAlign='right';g.fillText(gd>0?'DESCEND':'CLIMB',W-6,H-8);}
}

// ---- AUTO
function apick(i){var ds=(R.d&&R.d.dests)||[];if(R.page=='AUTO'&&R.d.pilot&&i>=0&&i<ds.length&&!(R.d.pick&&R.d.pick.key==ds[i].key))go('pick',ds[i].key);}
function auto(d){
var i,h='',p=!!d.pilot,plan=d.plan||null,pk=d.pick||null,ds=d.dests||[],st=String(d.status||'OFF'),cut=st.indexOf(':');
var head=cut>0?st.slice(0,cut):st,tail=cut>0?st.slice(cut+1).replace(/^\s+/,''):st=='OFF'?'No flight plan, no approach: flown by hand.':'';
$('a_stat').className='an '+(st=='OFF'?'off':d.flare?'amber':'green');
$('a_stat').innerHTML='<b>'+esc(head)+'</b>'+esc(tail);
$('a_fuel').innerHTML='<b>'+fig(d.fuel)+' <small>units</small></b>FUEL IN THE TANK';
$('a_size').innerHTML=num(d.w)+' x '+num(d.h)+' tiles &middot; HEADING '+esc(d.heading||'- -');
plot(d,plan);
// the plan's legs, the runway last
h='';
if(plan){var legs=plan.legs||[],cur=-1,n=4;for(i=0;i<legs.length;i++)if(legs[i].now)cur=i;
var from=Math.max(0,Math.min(cur<0?0:cur,legs.length-n)),to=Math.min(legs.length,from+n);
$('a_pl').innerHTML=legs.length?(cur>=0?'LEG '+(cur+1)+' OF '+legs.length:legs.length+(legs.length==1?' LEG':' LEGS')):'IN THIS LAND';
if(from>0)h+='<div class="it dim"><span class="n dim">..</span><span class="t">'+from+(from==1?' leg':' legs')+' before</span></div>';
for(i=from;i<to;i++)h+='<div class="it'+(i==cur?' now':'')+'"><span class="n">'+(i+1)+'</span><span class="t" title="'+esc(legs[i].place)+'">'+esc(legs[i].place).toUpperCase()+' &middot; '+esc(legs[i].side)+' EDGE</span></div>';
if(to<legs.length)h+='<div class="it dim"><span class="n dim">..</span><span class="t">'+(legs.length-to)+(legs.length-to==1?' leg':' legs')+' more</span></div>';
h+='<div class="it'+(cur<0&&plan.here?' now':'')+'" style="border-bottom:0"><span class="n">END</span><span class="t" title="'+esc(plan.runway)+'">'+esc(plan.runway)+' &middot; LAND '+esc(plan.land)+(plan.here?'':' &middot; '+esc(plan.place).toUpperCase())+'</span></div>';}
else{$('a_pl').innerHTML='';h='<div class="it dim" style="border-bottom:0"><span class="t">'+(d.coupled?'No flight plan: approach mode flies her.':'No flight plan is set.')+'</span></div>';}
if(d.coupled)h+='<div class="lamps" style="margin-top:5px;margin-bottom:-4px">'+lampH('ARMED','lit')+lampH('LOC',d.captured?'green':'')+lampH('GS',d.gs_captured?'green':'')+lampH('FLARE',d.flare?'amber':'')+(d.go_arounds?lampH(num(d.go_arounds)+' ROUND','amber'):'')+'</div>';
$('a_legs').innerHTML=h;
// the trip to the runway picked, before it is set
if(pk){var need=Number(pk.need)||0,held=Number(pk.held)||0,full=Math.max(need,held,1)*1.08,x=Number(pk.crossings)||0;
$('a_trip').innerHTML=num(pk.tiles)+' tiles'+(x?' &middot; '+x+(x==1?' crossing':' crossings'):'');
h='<div class="gr"><span class="k">FUEL NEEDED</span><span class="v'+(pk.short?' bad':'')+'">'+fig(need)+' <small>/ '+fig(held)+' held'+(pk.short?' - SHORT':'')+'</small></span></div>';
h+='<div class="bar" style="margin-bottom:6px"><i style="width:'+(need/full*100)+'%;background:'+(pk.short?C.red:C.fg)+'"></i><b class="g2" style="left:'+(held/full*100)+'%"></b></div>';
h+='<div id="a_sum" title="'+esc(pk.summary||'')+'">'+esc(pk.summary||'')+'</div>';}
else{$('a_trip').innerHTML='';h='<div class="dim" style="font-size:11px;line-height:14px;padding-bottom:2px">'+(ds.length?'Click a runway above to reckon the trip and its fuel before the plan is set.':'No runway to fly to is known. REFRESH looks again.')+'</div>';}
$('a_pick').innerHTML=h;
// the keys
h=key('ak_set','SET PLAN','','go(\'set\')',p&&!!pk)+key('ak_force','SET ANYWAY','','go(\'force\')',p&&!!pk&&!!pk.short,'stop');
h+=key('ak_cancel','CANCEL','','go(\'cancel\')',p&&(!!plan||!!d.coupled))+key('ak_refresh','REFRESH','','go(\'refresh\')',p);
$('a_ctl').innerHTML=h;$('a_who').innerHTML=p?'PILOT':'WATCHING';$('a_note').innerHTML=watching(d);
// the runways a plan can end on
var room=Math.max(2,Math.floor(($('a_dests').clientHeight-8)/27)),show=[],sel=-1;
for(i=0;i<ds.length;i++){show.push(i);if(pk&&ds[i].key==pk.key)sel=i;}
var more=show.length-room;if(more>0){show=show.slice(0,room-1);if(sel>=room-1)show[room-2]=sel;}
h='';for(i=0;i<show.length;i++){var t=ds[show[i]],tx=Number(t.crossings)||0;h+='<div class="tg sm'+(show[i]==sel?' on':'')+(p?'':' ro')+'"'+(p?' onclick="apick('+show[i]+')"':'')+' title="'+esc(t.place)+': '+esc(t.runway)+'"><span class="tk">'+(tx?'AWAY':'HERE')+'</span><span class="tn">'+esc(t.runway)+(tx?' &middot; '+esc(t.place).toUpperCase():'')+'</span><span class="ta">'+tx+'</span></div>';}
if(more>0)h+='<div class="tg sm more"><span class="tn">'+(more+1)+' more beyond</span></div>';
$('a_dests').innerHTML=h||'<div class="dim" style="padding:4px 2px;line-height:16px">No runway is known in this land or the lands she can reach.</div>';
}
function plot(d,plan){
var box=$('a_plotbox'),cv=$('a_plot'),g=canvasIn(box,cv);if(!g)return;
var W=cv.width,H=cv.height,w=Math.max(1,Number(d.w)||1),hh=Math.max(1,Number(d.h)||1),pad=24,S=Math.min((W-pad*2)/w,(H-pad*2)/hh),x0=Math.round((W-w*S)/2),y0=Math.round((H+hh*S)/2),x1=x0+w*S,yt=y0-hh*S,i,v;
function P(x,y){return [x0+(Math.max(0.5,Math.min(w+0.5,x))-0.5)*S,y0-(Math.max(0.5,Math.min(hh+0.5,y))-0.5)*S];}
var taken=[];
function label(text,x,y,col,bold){
g.font=(bold?'bold ':'')+'11px '+FONT;var tw=g.measureText(text).width+6,lx=x,k,m,hit;
if(lx+tw>x1-2)lx=x-tw-24;if(lx<x0+2)lx=x0+2;
if(y<yt+12)y=yt+12;if(y>y0-4)y=y0-4;
for(k=0;k<8;k++){hit=false;for(m=0;m<taken.length;m++)if(lx<taken[m][0]+taken[m][2]&&lx+tw>taken[m][0]&&y-11<taken[m][1]+2&&y+2>taken[m][1]-11){hit=true;break;}if(!hit)break;y+=13;}
taken.push([lx,y,tw]);
g.fillStyle='rgba(3,7,10,0.82)';g.fillRect(lx,y-10,tw,13);g.fillStyle=col;g.textAlign='left';g.fillText(text,lx+3,y);
}
// the land, north up
var step=w>320?100:w>130?50:w>60?20:10;
g.fillStyle='#050d12';g.fillRect(x0,yt,w*S,hh*S);
g.strokeStyle=C.grid;g.lineWidth=1;g.beginPath();
for(v=step;v<w;v+=step){g.moveTo(Math.round(x0+v*S)+0.5,yt);g.lineTo(Math.round(x0+v*S)+0.5,y0);}
for(v=step;v<hh;v+=step){g.moveTo(x0,Math.round(y0-v*S)+0.5);g.lineTo(x1,Math.round(y0-v*S)+0.5);}
g.stroke();
g.strokeStyle=C.mid;g.lineWidth=1.5;g.strokeRect(x0+0.5,yt+0.5,w*S-1,hh*S-1);
g.font='10px '+FONT;g.fillStyle=C.dim;g.textAlign='center';
g.fillText('N',(x0+x1)/2,yt-7);g.fillText('S',(x0+x1)/2,y0+14);g.fillText('W',x0-11,(yt+y0)/2+3);g.fillText('E',x1+11,(yt+y0)/2+3);
g.textAlign='left';g.fillText('GRID '+step+' TILES',x0,y0+14);
var here=Number(d.x)>0&&Number(d.y)>0?P(Number(d.x),Number(d.y)):null,goal=d.goal&&d.goal.length>1?P(Number(d.goal[0]),Number(d.goal[1])):null;
var td=plan&&plan.here&&plan.tx?P(Number(plan.tx),Number(plan.ty)):null,aim=goal||td;
// the way the plan flies from here
if(here&&aim){g.strokeStyle=C.amber;g.lineWidth=1.5;if(g.setLineDash)g.setLineDash([6,5]);g.beginPath();g.moveTo(here[0],here[1]);g.lineTo(aim[0],aim[1]);g.stroke();if(g.setLineDash)g.setLineDash([]);}
// the runways, each with the way it is landed on
var ss=d.strips||[];
for(i=0;i<ss.length;i++){var s=ss[i],sp=P(Number(s.x),Number(s.y)),sv=dirv(s.land),mine=!!td&&plan.runway==s.name,sc=mine?C.amber:C.fg;
g.strokeStyle=sc;g.fillStyle=sc;
if(sv){var fx=sv[0],fy=-sv[1],qx=-fy,qy=fx;
g.lineWidth=3;g.beginPath();g.moveTo(sp[0]+qx*7,sp[1]+qy*7);g.lineTo(sp[0]-qx*7,sp[1]-qy*7);g.stroke();
g.lineWidth=2;g.beginPath();g.moveTo(sp[0],sp[1]);g.lineTo(sp[0]+fx*15,sp[1]+fy*15);g.stroke();
g.beginPath();g.moveTo(sp[0]+fx*21,sp[1]+fy*21);g.lineTo(sp[0]+fx*13+qx*4.5,sp[1]+fy*13+qy*4.5);g.lineTo(sp[0]+fx*13-qx*4.5,sp[1]+fy*13-qy*4.5);g.closePath();g.fill();}
else g.fillRect(sp[0]-4,sp[1]-4,8,8);
label(String(s.name||''),sp[0]+(sv&&sv[0]>0?-10-g.measureText(String(s.name||'')).width-6:12),sp[1]+(sv&&sv[0]?-8:4),sc,mine);}
// where the plan lands, or the edge this leg flies for
if(td){g.strokeStyle=C.amber;g.lineWidth=2;g.beginPath();g.arc(td[0],td[1],10,0,Math.PI*2);g.stroke();
var known=false;for(i=0;i<ss.length;i++)if(ss[i].name==plan.runway)known=true;
if(!known)label(String(plan.runway||'LAND'),td[0]+14,td[1]+4,C.amber,1);}
if(goal){g.fillStyle=C.bg;g.strokeStyle=C.amber;g.lineWidth=2;g.beginPath();g.moveTo(goal[0],goal[1]-8);g.lineTo(goal[0]+8,goal[1]);g.lineTo(goal[0],goal[1]+8);g.lineTo(goal[0]-8,goal[1]);g.closePath();g.fill();g.stroke();
var side='';if(plan&&plan.legs)for(i=0;i<plan.legs.length;i++)if(plan.legs[i].now)side=String(plan.legs[i].side||'')+' ';
label(side+'EDGE',goal[0]+13,goal[1]+4,C.amber,1);}
// her
if(here){var hv=dirv(d.heading);if(hv)dart(g,here[0],here[1],hv,8,C.hot);else{g.fillStyle=C.hot;g.beginPath();g.arc(here[0],here[1],5,0,Math.PI*2);g.fill();}
label(d.airborne?'HER':'HER, ON THE GROUND',here[0]+14,here[1]+16,C.hot);}
else{g.fillStyle=C.dim;g.textAlign='center';g.font='11px '+FONT;g.fillText('HER PLACE IS NOT KNOWN',(x0+x1)/2,(yt+y0)/2);}
}
var PAGES={DRIVE:drive,LINE:line,STOP:stopPage,FLIGHT:flight,ILS:ils,AUTO:auto};

document.onkeydown=function(e){e=e||window.event;var t=e.target||e.srcElement;if(t&&(t.tagName=='INPUT'||t.tagName=='TEXTAREA'))return;
if(e.ctrlKey||e.altKey||e.metaKey)return;
var k=e.keyCode,ps=R.pages||[],i,n=k>=49&&k<=57?k-48:k>=97&&k<=105?k-96:0,used=false;
if(n&&n<=ps.length){if(!e.repeat)turn(n-1);used=true;}
else if((R.page=='DRIVE'||R.page=='STOP')&&SHOWN==R.page){for(i=0;i<KEYS.length;i++)if(KEYS[i][0]==k){used=true;var c=ctlIndex(KEYS[i][1]);if(c>=0&&!e.repeat){go('control',KEYS[i][1]);flash((SHOWN=='STOP'?'sb':'cb')+c);}break;}}
else if(R.page=='FLIGHT'&&SHOWN=='FLIGHT'){for(i=0;i<FKEYS.length;i++)if(FKEYS[i][0]==k){used=true;if(R.d&&R.d.pilot&&!e.repeat){fly(FKEYS[i][1]);flash('fk_'+FKEYS[i][1]);}break;}}
if(!used)return;
if(e.preventDefault)e.preventDefault();return false;};
window.onresize=function(){render();};
setInterval(function(){if(SAID&&new Date().getTime()-saidAt>=5000)status();},500);
render();
</script></body></html>"}
