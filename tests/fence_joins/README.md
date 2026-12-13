# Fence and railing joins

`python3 tests/fence_joins/run.py --byond-bin <BYOND bin>` compiles the
committed game sources with normal startup disabled and, on a 24x24 world,
checks `code/game/objects/structures/fence_joins.dm` and the joins in
`railing_built.dm`:

- every joining fence style (wooden, picket, metal picket, iron, with damage
  levels) has its post and four arm pieces; every built railing kind has its
  body, both end posts and its gate pictures;
- a lone fence runs the way it was built (the iron fence's pictures the other
  way round) and turns with it;
- a pen's corners turn, its sides run, a gate in a side is joined; tees,
  crosses, north-south ends (stop at the post) and east-west ends (run across)
  draw the right arms; different wooden fences join; damage shows on the joined
  pieces; removing a fence unjoins its neighbours; a broken grille takes no part;
- a run of railings has no posts between tiles and a post at each end; two
  railings meeting on one tile share one corner post; an outer corner draws one
  post moved over the other railing; railings beside a gate drop their posts;
  another style keeps its posts; removing one puts the posts back;
- no runtime errors.

With `CIV13_PROBE_RENDER_DIR=<absolute dir>` it also writes `fence_joins.png`
and `railing_joins.png`, rendered from the real atoms by
`tests/visible_connections/render.dm`.
