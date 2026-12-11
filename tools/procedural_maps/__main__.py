"""Generate, validate, export and inspect new offline geography bundles."""
import argparse
import json
from pathlib import Path
import sys
from .bundle import write_bundle,verify_bundle
from .configuration import preset,port_surface_preset,oceanic_preset,barren_surface_preset,relief_preset,validate_config
from .io import read_json,new_output,json_text
from .river_graph import river_graph_preset
from .source_audit import audit
from .generator import generate
from .validator import validate,unchanged


def _sea_sides(text,coast):
    if text is None:return (coast or 'S',)
    sides=[s.strip().upper() for s in text.split(',')]
    if not sides or any(s not in ('N','S','E','W') for s in sides) or len(set(sides))!=len(sides):
        raise ValueError('--sea-sides takes distinct edges from N, S, E and W, separated by commas')
    if coast is not None and coast not in sides:raise ValueError('--coast must be one of --sea-sides')
    return tuple(sides)


def _islands(text):
    if text is None:return None
    parts=text.split(',')
    if len(parts)!=2 or not all(p.strip().isdigit() for p in parts):raise ValueError('--islands takes LO,HI, for example 3,5')
    lo,hi=(int(p) for p in parts)
    if not 1<=lo<=hi<=24:raise ValueError('--islands needs 1 <= LO <= HI <= 24')
    return [lo,hi]


def main(argv=None):
    parser=argparse.ArgumentParser(description=__doc__)
    commands=parser.add_subparsers(dest='command',required=True)
    p=commands.add_parser('preset',help='write a complete versioned config to a new JSON file')
    p.add_argument('--profile',choices=['SURFACE','OCEANIC','UNDERGROUND_CAVERN'],default='SURFACE')
    p.add_argument('--legacy',action='store_true');p.add_argument('--coast',choices=['N','S','E','W'])
    p.add_argument('--barren',action='store_true',help='SURFACE only: dry, cold, bare variant for playable --skin barren')
    p.add_argument('--river-graph',action='store_true',help='SURFACE only: declared two-network river graph (south coast)')
    p.add_argument('--lake-rivers',action='store_true',help='OCEANIC only: some island lakes drain to the sea by a river')
    p.add_argument('--relief',action='store_true',help='SURFACE only: a relief land (schema 4) whose coasts, ranges, rivers and lakes scale with its size')
    p.add_argument('--sea-sides',help='--relief only: the edges facing open sea, e.g. S or E,S (default: --coast, or S)')
    p.add_argument('--islands',help='--relief only: an archipelago of LO,HI islands (1..24) instead of a mainland')
    p.add_argument('--seed',default='ports-0');p.add_argument('--width',type=int,default=64);p.add_argument('--height',type=int,default=80)
    p.add_argument('--out',required=True,type=Path)
    p=commands.add_parser('generate',help='one candidate, with DMM and sidecar; rejects explicitly')
    p.add_argument('--config',required=True,type=Path);p.add_argument('--out',required=True,type=Path)
    p.add_argument('--catalog-root',type=Path);p.add_argument('--traversal',choices=['forward','reverse'],default='forward')
    p.add_argument('--no-preview',action='store_true')
    p=commands.add_parser('validate',help='validate typed IR only');p.add_argument('document',type=Path)
    p=commands.add_parser('validate-config',help='check configuration before generation');p.add_argument('document',type=Path)
    p=commands.add_parser('export',help='export existing IR and its manifest to a new bundle')
    p.add_argument('--ir',required=True,type=Path);p.add_argument('--manifest',required=True,type=Path)
    p.add_argument('--out',required=True,type=Path);p.add_argument('--catalog-root',type=Path);p.add_argument('--no-preview',action='store_true')
    p.add_argument('--catalog-version',choices=['civ13-static-layout/1','civ13-static-layout/2','civ13-static-layout/3','civ13-static-layout/4'],help='explicit catalog for a historical unbound manifest')
    p=commands.add_parser('verify',help='verify bundle hashes, sidecar binding, layout and catalog')
    p.add_argument('directory',type=Path);p.add_argument('--catalog-root',type=Path)
    p=commands.add_parser('playable',help='write a playable DMM (native supplies, ladders) from a verified bundle')
    p.add_argument('directory',type=Path);p.add_argument('--out',required=True,type=Path);p.add_argument('--catalog-root',type=Path)
    p.add_argument('--lapse',type=float,default=6.5,help='temperature drop in C per km of elevation, 0..10 (0 keeps the map flat-climate)')
    p.add_argument('--skin',choices=['native','barren','moon'],default='native',help='barren (Mars): regolith ground, frozen lakes and sea, dry channels, rocks only; moon: the same with grey lunar ground (SURFACE bundles)')
    p=commands.add_parser('land',help='write an expedition land (region map and report) from a world-chart template')
    p.add_argument('--template',required=True,type=Path,help='a template JSON object, as the world chart stores it')
    p.add_argument('--out',required=True,type=Path,help='a new folder for bundle/, land.dmm and land.json')
    p.add_argument('--catalog-root',type=Path)
    p.add_argument('--lapse',type=float,default=6.5)
    p.add_argument('--full-bundle',action='store_true',help='also keep the typed IR and sidecar in bundle/ (hundreds of megabytes for a large land)')
    p=commands.add_parser('survey',help='write the coarse survey map a mission console shows, from a SURFACE bundle')
    p.add_argument('directory',type=Path);p.add_argument('--out',required=True,type=Path);p.add_argument('--catalog-root',type=Path)
    p.add_argument('--cell-tiles',type=int,default=5,help='tiles per survey cell, 1..16')
    p=commands.add_parser('survey-check',help='exit 0 when a survey map was drawn from this bundle, 1 when not')
    p.add_argument('directory',type=Path);p.add_argument('--survey',required=True,type=Path);p.add_argument('--catalog-root',type=Path)
    p=commands.add_parser('audit-source',help='read-only classic map/source audit')
    p.add_argument('--catalog-root',type=Path);p.add_argument('--reference-image',type=Path)
    p=commands.add_parser('annotate-reference',help='source components and uncertain hydrology proposals')
    p.add_argument('--out',required=True,type=Path)
    p.add_argument('--catalog-root',type=Path)
    a=parser.parse_args(argv)
    try:
        if a.command=='preset':
            if a.profile!='SURFACE' and a.coast is not None:raise ValueError('--coast is a SURFACE-only control')
            if a.barren and (a.profile!='SURFACE' or a.legacy):raise ValueError('--barren is a non-legacy SURFACE-only control')
            if a.river_graph and (a.profile!='SURFACE' or a.legacy or a.barren or a.coast not in (None,'S')):raise ValueError('--river-graph is a non-legacy south-coast SURFACE control')
            if a.lake_rivers and (a.profile!='OCEANIC' or a.legacy):raise ValueError('--lake-rivers is a non-legacy OCEANIC-only control')
            if a.relief and (a.profile!='SURFACE' or a.legacy or a.barren or a.river_graph):raise ValueError('--relief is a non-legacy SURFACE control, without --barren or --river-graph')
            if (a.sea_sides is not None or a.islands is not None) and not a.relief:raise ValueError('--sea-sides and --islands are --relief controls')
            if a.islands is not None and (a.sea_sides is not None or a.coast is not None):raise ValueError('--islands faces every edge to the sea; leave out --sea-sides and --coast')
            c=port_surface_preset(a.seed,a.width,a.height,sea_side=a.coast or 'S') if a.profile=='SURFACE' and not a.legacy else preset(a.profile,a.seed)
            if a.barren:c=barren_surface_preset(a.seed,a.width,a.height,sea_side=a.coast or 'S')
            if a.river_graph:c=river_graph_preset(a.seed,a.width,a.height)
            if a.relief:c=relief_preset(a.seed,a.width,a.height,sea_sides=_sea_sides(a.sea_sides,a.coast),islands=_islands(a.islands))
            if a.profile=='OCEANIC' and not a.legacy:c=oceanic_preset(a.seed,a.width,a.height,lake_rivers=a.lake_rivers)
            if a.profile!='SURFACE' or a.legacy:c['dimensions'].update(width=a.width,height=a.height)
            errors=validate_config(c)
            if errors:print(json_text(dict(accepted=False,errors=errors)));return 1
            if a.out.suffix.lower()!='.json':raise ValueError('config output must end in .json')
            new_output(a.out).write_text(json_text(c),encoding='utf-8',newline='\n')
            result=dict(status='CONFIG_WRITTEN',path=str(a.out),generation_run=False)
        elif a.command in {'validate','validate-config'}:
            errors=(validate if a.command=='validate' else validate_config)(read_json(a.document))
            print(json_text(dict(accepted=not errors,scope='offline-ir-only' if a.command=='validate' else 'offline-config-only',errors=errors)))
            return 1 if errors else 0
        elif a.command=='generate':
            c=read_json(a.config)
            # Refuse an existing destination before spending generation time.
            folder=new_output(a.out,True)
            r=generate(c,traversal=a.traversal)
            if r['document'] is None:
                (folder/'rejection.json').write_text(json_text(r),encoding='utf-8',newline='\n')
                print(json_text(r));return 1
            # Just validated and hashed by the generator, and not changed below.
            with unchanged(r['document'],[],r['manifest']['generation_result']['ir_sha256']):
                result=write_bundle(folder,r['document'],r['manifest'],a.catalog_root,not a.no_preview,fresh=True)
        elif a.command=='export':
            doc=read_json(a.ir);manifest=read_json(a.manifest);folder=new_output(a.out,True)
            result=write_bundle(folder,doc,manifest,a.catalog_root,not a.no_preview,a.catalog_version)
        elif a.command=='verify':result=verify_bundle(a.directory,a.catalog_root)
        elif a.command=='playable':
            from .playable import write
            result=write(a.directory,a.out,a.catalog_root,a.lapse,a.skin)
        elif a.command=='land':
            from .land import build_land
            result=build_land(read_json(a.template),a.out,a.catalog_root,a.lapse,a.full_bundle)
        elif a.command=='survey':
            from .survey import write as survey_write
            result=survey_write(a.directory,a.out,a.catalog_root,a.cell_tiles)
        elif a.command=='survey-check':
            from .survey import check as survey_check
            result=survey_check(a.directory,a.survey,a.catalog_root)
            print(json_text(result));return 0 if result['matches'] else 1
        elif a.command=='audit-source':result=audit(a.catalog_root,a.reference_image)
        else:
            from .reference_annotation import build
            result=build(a.catalog_root);new_output(a.out).write_text(json_text(result),encoding='utf-8',newline='\n')
        print(json_text(result));return 0
    except (OSError,ValueError,TypeError,KeyError,RecursionError) as e:
        print(json_text(dict(accepted=False,scope='offline-only',errors=[dict(code='INPUT',detail=str(e))])))
        return 2


if __name__=='__main__':raise SystemExit(main())
