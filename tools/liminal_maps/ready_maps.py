"""The ready-made Backrooms maps in maps/liminal, each one generated chapter bound to the escape round.

A server picks a map by its file name, so each file is named after its map ID. The seeds were
chosen so that no main-floor room appears on two of them.
"""
from pathlib import Path
from .native import ESCAPE_TYPES,dmm_text,mode_cells,parse_dmm
from .prototype import preset,generate

FOLDER=Path(__file__).resolve().parents[2]/'maps/liminal'
READY={'liminal_facility':('liminal-14',''),'liminal_facility_2':('liminal-45','/second'),'liminal_facility_3':('liminal-2','/third')}


def ready_document(name):
    result=generate(preset(READY[name][0]))
    if result['document'] is None:raise ValueError('READY_MAP: seed rejected for '+name)
    return result['document']


def ready_text(name):
    """The map file's text."""
    doc=ready_document(name);cells,_,_=mode_cells(doc,'escape')
    base=ESCAPE_TYPES['metadata']
    cells={p:tuple(base+READY[name][1] if part==base else part for part in entry) for p,entry in cells.items()}
    width,height=doc['blueprint']['width'],doc['blueprint']['height']
    text=dmm_text(cells,width,height)
    if parse_dmm(text)!=(cells,width,height):raise ValueError('READY_MAP: parsed map differs for '+name)
    return text


def ready_maps(check=False):
    """Write every ready map, or with check compare the files with the generator. Returns the names that differ."""
    stale=[]
    for name in READY:
        path=FOLDER/(name+'.dmm');text=ready_text(name)
        if check:
            if not path.is_file() or path.read_text(encoding='utf-8')!=text:stale.append(name)
        else:
            FOLDER.mkdir(parents=True,exist_ok=True);path.write_text(text,encoding='utf-8',newline='\n')
    return stale
