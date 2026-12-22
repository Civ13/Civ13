"""Versioned, bounded offline configuration. Limits are provisional engineering caps.
Acceptance here is configuration consistency only, never runtime/resource admission.
"""
from copy import deepcopy
from .validator import canonical_hash,MAX_SIDE

CONFIG_VERSION="civ13-generation-config/1"
PORT_CONFIG_VERSION="civ13-generation-config/2"
OCEAN_CONFIG_VERSION="civ13-generation-config/3"
RELIEF_CONFIG_VERSION="civ13-generation-config/4"
BIOMES={"TEMPERATE","LUSH","STEPPE","ARID","DESERT","ALPINE","COAST","CAVERN"}
ROOT={"schema","profile","preset","seed","dimensions","biome_mix_pct","climate","water",
      "mountains","vegetation","resources","starts"}


def preset(profile="SURFACE",seed="0"):
    if profile not in {"SURFACE","OCEANIC","UNDERGROUND_CAVERN"}:raise ValueError("profile")
    d=dict(schema=CONFIG_VERSION,profile=profile,preset={"SURFACE":"TEMPERATE_REFERENCE",
            "OCEANIC":"ARCHIPELAGO","UNDERGROUND_CAVERN":"CONNECTED_CAVES"}[profile],seed=seed,
           dimensions=dict(width=155,height=225,layers={"SURFACE":2,"UNDERGROUND":1}),
           biome_mix_pct={"TEMPERATE":70,"STEPPE":20,"ARID":10},
           climate=dict(moisture_range=[20,80],temperature_c_range=[0,30]),
           water=dict(coverage_pct=[10,20],river_networks=[1,3],river_width_tiles=[2,5],
                      lake_count=[1,3],lake_area_pct=[3,12],swamp_pct=[0,4],sea_pct=[1,5]),
           mountains=dict(range_count=[0,2],range_min_area=32,range_width_tiles=[3,12]),
           vegetation=dict(suitable_site_density_pct=[10,35]),
           resources=dict(density_per_1000_land_tiles=[10,30]),
           starts=dict(count=18,min_spacing_tiles=8,max_route_tiles=60))
    if profile=="OCEANIC":
        d["biome_mix_pct"]={"COAST":60,"TEMPERATE":40}
        d["water"].update(coverage_pct=[60,85],sea_pct=[55,80],lake_area_pct=[1,3],swamp_pct=[0,2],river_networks=[0,2])
        d["mountains"]["range_count"]=[0,3];d["starts"]["count"]=6
    elif profile=="UNDERGROUND_CAVERN":
        d["biome_mix_pct"]={"CAVERN":100}
        d["climate"].update(moisture_range=[40,80],temperature_c_range=[5,20])
        d["water"].update(coverage_pct=[2,10],sea_pct=[0,0],lake_area_pct=[1,8],swamp_pct=[0,0],river_networks=[0,2])
        d["mountains"]["range_count"]=[0,0];d["starts"]["count"]=8
    return d


def _validate_v1(d):
    errors=[]
    def fail(code,detail):errors.append({"code":code,"detail":detail})
    def require(v,label):
        if not v:raise ValueError(label)
    def exact(v,keys,label):require(type(v) is dict and set(v)==set(keys),label)
    def integer(v,lo,hi):return type(v) is int and lo<=v<=hi
    def interval(v,lo,hi,label):
        require(type(v) is list and len(v)==2 and all(integer(i,lo,hi) for i in v) and v[0]<=v[1],label)
    try:
        exact(d,ROOT,"root keys: invariant switches and unknown controls forbidden")
        require(d["schema"]==CONFIG_VERSION,"schema")
        require(d["profile"] in {"SURFACE","OCEANIC","UNDERGROUND_CAVERN"},"profile")
        require(d["preset"] in {"TEMPERATE_REFERENCE","ARCHIPELAGO","CONNECTED_CAVES","CUSTOM"},"preset")
        expected={"SURFACE":"TEMPERATE_REFERENCE","OCEANIC":"ARCHIPELAGO","UNDERGROUND_CAVERN":"CONNECTED_CAVES"}[d["profile"]]
        require(d["preset"] in {expected,"CUSTOM"},"preset/profile mismatch")
        require(type(d["seed"]) is str and d["seed"].isascii() and 1<=len(d["seed"])<=128,"ASCII seed")
        exact(d["dimensions"],{"width","height","layers"},"dimensions")
        require(all(integer(d["dimensions"][k],32,MAX_SIDE) for k in ["width","height"]),"dimensions 32..%d"%MAX_SIDE)
        require(d["dimensions"]["layers"]=={"SURFACE":2,"UNDERGROUND":1} and
                all(type(v) is int for v in d["dimensions"]["layers"].values()),"classic two-layer mapping")
        mix=d["biome_mix_pct"]
        require(type(mix) is dict and mix and set(mix)<=BIOMES and all(integer(v,0,100) for v in mix.values()) and sum(mix.values())==100,"land-biome percentages sum to 100")
        exact(d["climate"],{"moisture_range","temperature_c_range"},"climate")
        interval(d["climate"]["moisture_range"],0,100,"moisture range")
        interval(d["climate"]["temperature_c_range"],-50,50,"temperature range")
        exact(d["water"],{"coverage_pct","river_networks","river_width_tiles","lake_count","lake_area_pct","swamp_pct","sea_pct"},"water")
        for k in ["coverage_pct","lake_area_pct","swamp_pct","sea_pct"]:interval(d["water"][k],0,95,"water "+k)
        interval(d["water"]["river_networks"],0,8,"river networks")
        interval(d["water"]["river_width_tiles"],1,16,"river width")
        interval(d["water"]["lake_count"],0,12,"lake count")
        exact(d["mountains"],{"range_count","range_min_area","range_width_tiles"},"mountains")
        interval(d["mountains"]["range_count"],0,6,"range count")
        require(integer(d["mountains"]["range_min_area"],3,4096),"range area")
        interval(d["mountains"]["range_width_tiles"],2,32,"range width")
        exact(d["vegetation"],{"suitable_site_density_pct"},"vegetation")
        interval(d["vegetation"]["suitable_site_density_pct"],0,70,"vegetation density")
        exact(d["resources"],{"density_per_1000_land_tiles"},"resources")
        interval(d["resources"]["density_per_1000_land_tiles"],1,100,"resource density")
        exact(d["starts"],{"count","min_spacing_tiles","max_route_tiles"},"starts")
        for k,lo,hi in [("count",1,64),("min_spacing_tiles",3,64),("max_route_tiles",8,256)]:
            require(integer(d["starts"][k],lo,hi),"starts "+k)
    except (ValueError,TypeError,KeyError) as e:
        return [{"code":"CONFIG_SCHEMA","detail":str(e)}]
    w,h=d["dimensions"]["width"],d["dimensions"]["height"]
    water=d["water"];mount=d["mountains"];mix=d["biome_mix_pct"]
    land_max=w*h*(100-water["coverage_pct"][0])/100
    if sum(water[k][0] for k in ["lake_area_pct","swamp_pct","sea_pct"])>water["coverage_pct"][1]:
        fail("CONFIG_WATER_BUDGET","minimum lake+swamp+sea coverage exceeds total water maximum")
    if any(water[k][1]>water["coverage_pct"][1] for k in ["lake_area_pct","swamp_pct","sea_pct"]):
        fail("CONFIG_WATER_BUDGET","water component maximum exceeds total maximum")
    if water["lake_count"][1]==0 and water["lake_area_pct"][1]>0 or water["lake_count"][0]>0 and water["lake_area_pct"][1]==0:
        fail("CONFIG_LAKE_CONFLICT","lake count and area contradict")
    if water["coverage_pct"][1]==0 and (water["river_networks"][1]>0 or water["lake_count"][1]>0):
        fail("CONFIG_WATER_CONFLICT","dry config requests water features")
    if mount["range_count"][0]*mount["range_min_area"]>land_max:
        fail("CONFIG_RANGE_BUDGET","minimum ranges cannot fit even the maximum dry land")
    if water["river_width_tiles"][1]>=min(w,h)//2 or mount["range_width_tiles"][1]>=min(w,h):
        fail("CONFIG_SCALE","requested feature width incompatible with dimensions")
    if d["starts"]["count"]*9>land_max or (d["starts"]["count"]>1 and d["starts"]["min_spacing_tiles"]>w+h-2):
        fail("CONFIG_START_CAPACITY","necessary start-clearance or separation bound cannot fit")
    # These tests reject obvious contradictions; complete packing is checked on generated geometry.
    moisture=d["climate"]["moisture_range"]
    if mix.get("LUSH",0)>0 and moisture[1]<65 or mix.get("DESERT",0)>0 and moisture[0]>30:
        fail("CONFIG_CLIMATE","requested biome has no valid moisture envelope")
    if mix.get("LUSH",0)>0 and mix.get("DESERT",0)>0 and not all(mix.get(k,0)>0 for k in ["TEMPERATE","STEPPE","ARID"]):
        fail("CONFIG_ECOTONE","lush and desert require intermediate land biomes")
    if d["profile"]=="UNDERGROUND_CAVERN":
        if mix!={"CAVERN":100} or mount["range_count"][1]>0 or water["sea_pct"][1]>0:
            fail("CONFIG_PROFILE","caverns require cavern catalog; no surface ranges or sea in this preset family")
    elif mix.get("CAVERN",0)>0:
        fail("CONFIG_PROFILE","surface profiles cannot request cavern land biome")
    if d["profile"]=="OCEANIC" and (water["sea_pct"][0]<50 or water["coverage_pct"][0]<50):
        fail("CONFIG_OCEANIC","oceanic family requires majority-water/sea lower bound")
    return errors


def port_surface_preset(seed="ports-0",width=155,height=225,*,sea_side="S"):
    """Explicit graph family: 2-3 edge inlets -> confluence -> lake -> sea/edge."""
    d=preset(seed=seed);d.update(schema=PORT_CONFIG_VERSION,preset="CUSTOM")
    d["dimensions"].update(width=width,height=height)
    d["water"].update(river_networks=[1,1],lake_count=[1,1],lake_area_pct=[4,7],
                      coverage_pct=[12,26],river_width_tiles=[3,3],sea_pct=[2,4],swamp_pct=[0,4])
    d["starts"]["count"]=6 if width<100 else 18
    def span(n,pct):
        center=n*pct//100;return [center-1,center+1]
    inlet_sides=[s for s in ["W","N","E"] if s!=sea_side]
    d["surface_layout"]={"sea_side":sea_side,"inlets":[{"id":"inlet-"+s.lower(),"side":s,"span":span(width if s in {"N","S"} else height,62 if s in {"W","E"} else 27)} for s in inlet_sides],
                         "outlet":{"id":"outlet","kind":"SEA","side":sea_side,"span":span(width if sea_side in {"N","S"} else height,60)},
                         "junction_pct":[45,67],"lake_pct":[56,39],"climate_axis":[1,1]}
    if sea_side=='N':
        d['surface_layout'].update(junction_pct=[45,33],lake_pct=[56,61],climate_axis=[1,-1])
        for p in d['surface_layout']['inlets']:
            if p['side'] in {'W','E'}:p['span']=span(height,38)
    elif sea_side=='E':d['surface_layout'].update(junction_pct=[36,67],lake_pct=[65,40],climate_axis=[-1,1])
    elif sea_side=='W':d['surface_layout'].update(junction_pct=[67,55],lake_pct=[36,39],climate_axis=[1,-1])
    return d


def barren_surface_preset(seed="barren-0",width=200,height=200,*,sea_side="S"):
    """The surface port family made dry, cold and bare, for the barren-world skin.

    Same validated graph family as port_surface_preset; only the biome mix,
    climate, vegetation, ranges and start count change. Its water bodies are
    frozen or dry once `playable --skin barren` writes the region map.
    """
    d=port_surface_preset(seed,width,height,sea_side=sea_side)
    d["biome_mix_pct"]={"DESERT":70,"ARID":30}
    d["climate"]=dict(moisture_range=[0,30],temperature_c_range=[-50,-10])
    d["vegetation"]=dict(suitable_site_density_pct=[0,0])
    d["mountains"]["range_count"]=[1,3]
    d["starts"]["count"]=6
    return d


RELIEF_ROOT={"schema","profile","preset","seed","dimensions","biome_mix_pct","climate","relief_layout",
             "vegetation","resources","starts"}
RELIEF_LAYOUT={"form","sea_sides","islands","sea_pct","coast_roughness","coast_width_tiles","mountain_pct","hill_pct",
               "river_permille","river_max_half_width","lakes_per_100k_land","lake_max_pct","swamp_pct",
               "character","forest_pct","forest_density_pct","lone_trees_permille"}
RELIEF_CHARACTERS=("PLAIN","DELTA","HIGHLANDS","PLATEAU","FJORDS","MARSH","ISLES","VOLCANO")


def relief_preset(seed="relief-0",width=200,height=200,*,sea_sides=("S",),islands=None,character=None):
    """A land built from its relief (relief_generator.py): its coasts, ranges,
    rivers and lakes are shares of its area, so it suits any size. sea_sides are
    the edges that face open sea; islands=[lo,hi] makes an archipelago instead.
    character is what sort of land it is (RELIEF_CHARACTERS)."""
    d=dict(schema=RELIEF_CONFIG_VERSION,profile="SURFACE",preset="CUSTOM",seed=seed,
           dimensions=dict(width=width,height=height,layers={"SURFACE":2,"UNDERGROUND":1}),
           biome_mix_pct={"TEMPERATE":70,"STEPPE":30},
           climate=dict(moisture_range=[20,80],temperature_c_range=[0,30]),
           relief_layout=dict(form="MAINLAND",sea_sides=sorted(sea_sides),islands=[1,1],
                              sea_pct=[[0,0],[16,20],[24,30],[32,38],[40,48]][len(set(sea_sides))],
                              character=character or ("PLAIN" if islands is None else "ISLES"),
                              coast_roughness=2,coast_width_tiles=2,mountain_pct=[2,4],hill_pct=[5,9],
                              river_permille=[14,20],river_max_half_width=1,lakes_per_100k_land=[6,10],
                              lake_max_pct=6,swamp_pct=[0,0],
                              forest_pct=[30,40],forest_density_pct=45,lone_trees_permille=20),
           vegetation=dict(suitable_site_density_pct=[10,35]),
           resources=dict(density_per_1000_land_tiles=[10,30]),
           starts=dict(count=max(6,min(48,width*height//5000)),min_spacing_tiles=8,max_route_tiles=60))
    if islands is not None:
        d["relief_layout"].update(form="ISLANDS",sea_sides=["E","N","S","W"],islands=list(islands),sea_pct=[62,70])
        d["biome_mix_pct"]={"COAST":30,"TEMPERATE":70}
    return d


def _validate_relief(d):
    def bad(detail):return [{"code":"CONFIG_RELIEF_LAYOUT","detail":detail}]
    def integer(v,lo,hi):return type(v) is int and lo<=v<=hi
    def interval(v,lo,hi):return type(v) is list and len(v)==2 and all(integer(i,lo,hi) for i in v) and v[0]<=v[1]
    if type(d) is not dict or set(d)!=RELIEF_ROOT:return [{"code":"CONFIG_SCHEMA","detail":"root keys: invariant switches and unknown controls forbidden"}]
    # The shared controls are checked by the common rules, with a neutral water and mountain section.
    base={k:deepcopy(v) for k,v in d.items() if k!="relief_layout"}
    base.update(schema=CONFIG_VERSION,preset="CUSTOM",
                water=dict(coverage_pct=[0,95],river_networks=[0,8],river_width_tiles=[1,1],lake_count=[0,12],
                           lake_area_pct=[0,95],swamp_pct=[0,95],sea_pct=[0,95]),
                mountains=dict(range_count=[0,6],range_min_area=3,range_width_tiles=[2,2]))
    errors=_validate_v1(base)
    if errors:return errors
    if d["profile"]!="SURFACE" or d["preset"]!="CUSTOM":return bad("relief lands are SURFACE with preset CUSTOM")
    layout=d["relief_layout"]
    if type(layout) is not dict or set(layout)!=RELIEF_LAYOUT:return bad("layout keys")
    if layout["form"] not in ("MAINLAND","ISLANDS"):return bad("form is MAINLAND or ISLANDS")
    if layout["character"] not in RELIEF_CHARACTERS:return bad("character is one of "+", ".join(RELIEF_CHARACTERS))
    if (layout["form"]=="ISLANDS")!=(layout["character"] in ("ISLES","VOLCANO")):return bad("ISLES and VOLCANO are islands, the other characters a mainland")
    sides=layout["sea_sides"]
    if type(sides) is not list or not sides or sides!=sorted(set(sides)) or not set(sides)<={"N","S","E","W"}:return bad("sea_sides: sorted, distinct, one or more of E N S W")
    if not interval(layout["islands"],1,24):return bad("islands interval 1..24")
    if layout["form"]=="ISLANDS":
        if len(sides)!=4:return bad("islands lie in open sea on all four sides")
        if not interval(layout["sea_pct"],40,85):return bad("island sea share 40..85")
        if d["dimensions"]["width"]*d["dimensions"]["height"]<layout["islands"][1]*1600:return bad("too many islands for this size")
    else:
        if layout["islands"]!=[1,1]:return bad("a mainland is one land: islands [1,1]")
        if not interval(layout["sea_pct"],6,60):return bad("mainland sea share 6..60")
    for key,lo,hi in (("mountain_pct",0,25),("hill_pct",0,30),("river_permille",0,60),("lakes_per_100k_land",0,60),("swamp_pct",0,30),("forest_pct",0,95)):
        if not interval(layout[key],lo,hi):return bad("%s interval %d..%d"%(key,lo,hi))
    for key,lo,hi in (("coast_roughness",1,3),("coast_width_tiles",1,4),("river_max_half_width",0,2),("lake_max_pct",0,15),
                      ("forest_density_pct",0,80),("lone_trees_permille",0,200)):
        if not integer(layout[key],lo,hi):return bad("%s %d..%d"%(key,lo,hi))
    mix={k:v for k,v in d["biome_mix_pct"].items() if v}
    chain=["LUSH","TEMPERATE","STEPPE","ARID","DESERT"]
    if set(mix)-set(chain)-{"COAST"}:return bad("land biomes are the lush-to-desert chain, with COAST for shores")
    indices=[i for i,b in enumerate(chain) if b in mix]
    if not indices or indices!=list(range(min(indices),max(indices)+1)):return bad("climate bands must be a run of the lush-to-desert chain")
    if mix.get("COAST",0)>60:return bad("COAST is at most 60 percent")
    return []


def _validate_config(d):
    if isinstance(d,dict) and d.get('schema')==RELIEF_CONFIG_VERSION:return _validate_relief(d)
    if isinstance(d,dict) and d.get('schema')==OCEAN_CONFIG_VERSION:
        base=deepcopy(d);layout=base.pop('ocean_layout',None);base['schema']=CONFIG_VERSION
        errors=_validate_v1(base)
        if errors:return errors
        def bad(detail):return [{'code':'CONFIG_OCEAN_LAYOUT','detail':detail}]
        if d['profile']!='OCEANIC':return bad('schema 3 is the oceanic island family only')
        base_keys={'island_count','island_min_area','island_gap_tiles','ship_radius','coast_width_tiles','climate_axis'}
        if type(layout) is not dict or set(layout) not in (base_keys,base_keys|{'lake_rivers'}):return bad('ocean layout keys')
        count=layout['island_count']
        if type(count) is not list or len(count)!=2 or any(type(v) is not int for v in count) or not 2<=count[0]<=count[1]<=6:return bad('island count interval 2..6')
        for key,lo,hi in [('island_min_area',32,8192),('island_gap_tiles',4,24),('ship_radius',1,3),('coast_width_tiles',1,4)]:
            if type(layout[key]) is not int or not lo<=layout[key]<=hi:return bad(key+' bounds')
        axis=layout['climate_axis']
        if type(axis) is not list or len(axis)!=2 or any(type(v) is not int or not -4<=v<=4 for v in axis) or axis==[0,0]:return bad('nonzero climate axis -4..4')
        if layout['island_gap_tiles']<2*layout['ship_radius']+2:return bad('island gap must fit ship diameter plus two shore cells')
        water=d['water'];starts=d['starts'];mount=d['mountains']
        if water['swamp_pct']!=[0,0]:return bad('island swamps are not implemented; require zero')
        if 'lake_rivers' not in layout:
            if water['river_networks']!=[0,0]:return bad('island rivers need ocean_layout lake_rivers; otherwise require river_networks [0,0]')
        else:
            rivers=layout['lake_rivers']
            if type(rivers) is not list or len(rivers)!=2 or any(type(v) is not int for v in rivers) or not 0<=rivers[0]<=rivers[1]<=count[0]:return bad('lake_rivers interval 0..minimum island count')
            if water['river_networks']!=rivers:return bad('river_networks must equal lake_rivers: each river is one island lake draining to the sea')
            if rivers[1] and water['river_width_tiles'][1]>3:return bad('island lake rivers are 1..3 tiles wide')
        if water['lake_count']!=count or water['lake_area_pct'][0]<1:return bad('one positive inland terminal lake per island; lake count interval must equal island count')
        if starts['count']<count[1]:return bad('at least one start per island for every candidate')
        if mount['range_count'][1]>count[0]:return bad('at most one range per island in this slice')
        area=d['dimensions']['width']*d['dimensions']['height']
        if count[0]*layout['island_min_area']>area*(100-water['coverage_pct'][0])//100:return bad('minimum dry island areas exceed land budget')
        if sum(d['biome_mix_pct'].get(k,0) for k in ['COAST','LUSH','TEMPERATE','STEPPE','ARID','DESERT'])!=100:return bad('unsupported oceanic biome')
        chain=[k for k in ['LUSH','TEMPERATE','STEPPE','ARID','DESERT'] if d['biome_mix_pct'].get(k,0)]
        indices=[['LUSH','TEMPERATE','STEPPE','ARID','DESERT'].index(k) for k in chain]
        if indices and indices!=list(range(min(indices),max(indices)+1)):return bad('interior climate sequence cannot skip transition biomes')
        return []
    if not isinstance(d,dict) or d.get("schema")!=PORT_CONFIG_VERSION:return _validate_v1(d)
    base=deepcopy(d);layout=base.pop("surface_layout",None);base["schema"]=CONFIG_VERSION
    errors=_validate_v1(base)
    if errors:return errors
    def bad(detail):return [{"code":"CONFIG_PORT_LAYOUT","detail":detail}]
    def exact(v,keys):return type(v) is dict and set(v)==set(keys)
    def ints(v,n,lo,hi):return type(v) is list and len(v)==n and all(type(i) is int and lo<=i<=hi for i in v)
    if d["profile"]!="SURFACE":return bad("config v2 currently supports SURFACE only")
    from .river_graph import is_graph_layout,validate_layout
    if is_graph_layout(layout):
        problem=validate_layout(d)
        return bad(problem) if problem else []
    if not exact(layout,{"sea_side","inlets","outlet","junction_pct","lake_pct","climate_axis"}):return bad("layout keys")
    if layout["sea_side"] not in {"N","S","E","W","NONE"}:return bad("sea side")
    if type(layout["inlets"]) is not list or not 2<=len(layout["inlets"])<=3:return bad("2..3 inlet ports required")
    if not exact(layout["outlet"],{"id","kind","side","span"}) or layout["outlet"]["kind"] not in {"SEA","EDGE"}:return bad("outlet kind/keys")
    if not ints(layout["junction_pct"],2,15,85) or not ints(layout["lake_pct"],2,15,85):return bad("feature positions 15..85 percent")
    if sum(abs(a-b) for a,b in zip(layout["junction_pct"],layout["lake_pct"]))<20:return bad("junction/lake anchors too close")
    if not ints(layout["climate_axis"],2,-4,4) or layout["climate_axis"]==[0,0]:return bad("climate axis must be nonzero integer vector -4..4")
    w,h=d["dimensions"]["width"],d["dimensions"]["height"];ids=set();occupied=set()
    for i,p in enumerate(layout["inlets"]+[layout["outlet"]]):
        if not exact(p,{"id","side","span"} if i<len(layout["inlets"]) else {"id","kind","side","span"}):return bad("port keys")
        if type(p["id"]) is not str or not 1<=len(p["id"])<=40 or p["id"] in ids:return bad("unique short port IDs required")
        ids.add(p["id"])
        if p["side"] not in {"N","S","E","W"}:return bad("port side")
        length=w if p["side"] in {"N","S"} else h
        if not ints(p["span"],2,1,length-2) or not 1<=p["span"][1]-p["span"][0]+1<=16:return bad("port span must be ordered, width 1..16 and exclude corners")
        for offset in range(p["span"][0],p["span"][1]+1):
            key=(p["side"],offset)
            if key in occupied:return bad("overlapping edge-port spans")
            occupied.add(key)
    outlet=layout["outlet"]
    if outlet["kind"]=="SEA":
        if layout["sea_side"]!=outlet["side"] or d["water"]["sea_pct"][0]<=0:return bad("sea outlet requires positive coast on the same side")
        if any(p["side"]==layout["sea_side"] for p in layout["inlets"]):return bad("inlet cannot occupy the solid sea coast side")
    elif layout["sea_side"]!="NONE" or d["water"]["sea_pct"]!=[0,0]:return bad("edge outlet family requires sea NONE and sea_pct [0,0]")
    if d["water"]["river_networks"]!=[1,1] or d["water"]["lake_count"]!=[1,1]:return bad("v2 slice requires one connected network and one through-lake")
    return []


def validate_config(d):
    try:return _validate_config(d)
    except (TypeError,KeyError,ValueError) as e:return [{"code":"CONFIG_SCHEMA","detail":"malformed versioned configuration: "+str(e)}]


def oceanic_preset(seed='ocean-0',width=64,height=80,*,lake_rivers=False):
    """Versioned archipelago family; old v1 ocean configs remain unimplemented.

    lake_rivers=True lets one or two island lakes drain to the sea by a river."""
    d=preset('OCEANIC',seed);d.update(schema=OCEAN_CONFIG_VERSION,preset='CUSTOM')
    d['dimensions'].update(width=width,height=height)
    d['biome_mix_pct']={'COAST':40,'TEMPERATE':60}
    d['climate'].update(moisture_range=[35,75],temperature_c_range=[15,30])
    d['water'].update(coverage_pct=[65,82],sea_pct=[65,75],river_networks=[0,0],
                      lake_count=[2,3],lake_area_pct=[1,2],swamp_pct=[0,0])
    d['mountains'].update(range_count=[0,1],range_min_area=16,range_width_tiles=[2,4])
    d['ocean_layout']=dict(island_count=[2,3],island_min_area=64,island_gap_tiles=6,
                           ship_radius=1,coast_width_tiles=2,climate_axis=[1,1])
    if lake_rivers:
        d['ocean_layout']['lake_rivers']=[1,2]
        d['water'].update(river_networks=[1,2],river_width_tiles=[1,2])
    return d


def seed_manifest(config,algorithm_version,content_version,profile_version):
    errors=validate_config(config)
    if errors:return {"status":"CONFIG_REJECTED","errors":errors}
    return {"status":"CONFIG_VALIDATED_OFFLINE_ONLY","schema":"civ13-seed-manifest/1",
            "algorithm_version":algorithm_version,"content_version":content_version,"profile_version":profile_version,
            "configuration":deepcopy(config),"configuration_sha256":canonical_hash(config),
            "layer_mapping":deepcopy(config["dimensions"]["layers"]),
            "required_invariants":"SPECIFICATION H1-H8/G1-G5/S1-S4; cannot be disabled",
            "native_resource_admission":"PENDING","generation_result":None}
