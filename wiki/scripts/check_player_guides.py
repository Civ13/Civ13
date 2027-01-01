"""Check current player guide content and rendered local links, including anchors."""
import re
from pathlib import Path
from urllib.parse import unquote, urlsplit

PAGES = ('index.md', 'New_Player_Guide.md', 'guides/Guide_to_Chemistry.md',
         'guides/Guide_to_Power.md', 'guides/Guide_to_Research.md',
         'gamemodes/Civilizations_and_Nomads.md', 'developers/Civ13_MCP.md',
         'guides/Guide_to_Farming.md', 'guides/Guide_to_Medical.md',
         'guides/Guide_to_Crafting.md', 'guides/Guide_to_Construction.md',
         'guides/Guide_to_Resource_Extraction.md', 'guides/Guide_to_Survival.md',
         'guides_overview.md', 'gamemodes/The_Art_of_the_Deal.md',
         'guides/Guide_to_Weapons.md', 'guides/Guide_to_Ranching.md',
         'guides/Guide_to_Cooking.md', 'gamemodes/Game_Modes.md',
         'gamemodes/Team_Combat.md', 'gamemodes/Football.md',
         'gamemodes/TDM_Barracks.md',
         'gamemodes/Voyage.md', 'gamemodes/wizard_boy.md',
         'gamemodes/wizard_boy_quickstart.md', 'gamemodes/Deep_Crew.md', 'gamemodes/Station_Crew.md', 'gamemodes/Station_Crew_Threats.md',
         'maps_overview.md', 'gamemodes/Battle_Royale.md',
         'gamemodes/Gladiators.md', 'gamemodes/Prison_Roleplay.md',
         'gamemodes/Colony_Building.md', 'gamemodes/Survival_Scenarios.md',
         'gamemodes/Events.md', 'maps/Battleroyale.md', 'maps/Hunt.md')


def check_public_content(page, source):
    # The authored beta map is an explicitly labeled archive entry, not a claim
    # that the Persistence game feature is available on the public server.
    if page in ('maps_overview.md', 'maps/Nomads_Maps.md'):
        assert 'outside the standard Nomads map-vote list' in source, page
        for target in ('maps/Persistence_Beta.md', 'Persistence_Beta.md'):
            source = source.replace(
                f'[Nations RP (Persistence Beta)]({target})', '[authored beta map]')
    if page == 'maps/Persistence_Beta.md':
        assert '**Map status:** Authored variant, outside the standard Nomads map-vote list.' in source, page
        source = source.replace('# Nations RP (Persistence Beta)', '# Authored beta map')
        source = source.replace('**Nations RP (Persistence BETA)**', '**Authored beta map**')
    assert 'Persistence' not in source and 'valzargaming.com:1714' not in source, page


def check(root=Path('book/html')):
    links = 0
    pages = sorted(str(path.relative_to('src')).replace('\\', '/')
                   for path in Path('src').rglob('*.md')
                   if path.name != 'SUMMARY.md'
                   and (root / path.relative_to('src').with_suffix('.html')).is_file())
    assert set(PAGES).issubset(pages), ('Missing player pages', set(PAGES) - set(pages))
    for page in pages:
        source = (Path('src') / page).read_text(encoding='utf-8')
        check_public_content(page, source)
        rendered = root / Path(page).with_suffix('.html')
        html = rendered.read_text(encoding='utf-8')
        html_no_pre = re.sub(r'<pre\b[^>]*>.*?</pre>', '', html, flags=re.S | re.I)
        for tag, target in re.findall(r'<(img|dmi-sprite|video|source)\b[^>]*\bsrc=["\x27]([^"\x27]+)["\x27]', html_no_pre, flags=re.I):
            url = urlsplit(target)
            assert not (url.scheme == 'https' and url.netloc.lower() == 'raw.githubusercontent.com'), (
                page, f'commit local sprite under src/images/ instead of hotlinking {target}')
            if url.scheme or url.netloc:
                continue
            assert (rendered.parent / unquote(url.path)).is_file(), (page, tag, target)
            links += 1
        for target in re.findall(r'(?<!!)\[[^\]]+\]\(([^)]+)\)', source):
            url = urlsplit(target)
            if url.scheme or url.netloc:
                continue
            path = rendered.parent / unquote(url.path) if url.path else rendered
            if path.suffix == '.md':
                path = path.with_suffix('.html')
            assert path.is_file(), (page, target)
            if url.fragment:
                contents = path.read_text(encoding='utf-8') if path != rendered else html
                fragment = re.escape(unquote(url.fragment))
                assert re.search(r'(?:id|name)=["\x27]' + fragment + r'["\x27]', contents), (page, target)
            links += 1
    chemistry = (root / 'guides/Guide_to_Chemistry.html').read_text(encoding='utf-8')
    power = (root / 'guides/Guide_to_Power.html').read_text(encoding='utf-8')
    assert all(term in chemistry for term in ('15-second', '9:1 blend', 'Fruit Protease', 'additional-chemical-reactions'))
    assert all(term in power for term in ('30 kW', '10 kW', 'stored chemical state', 'Electricity'))
    # mdBook 0.4.x embeds navigation; newer local versions also emit toc.html.
    navigation = root / ('toc.html' if (root / 'toc.html').is_file() else 'index.html')
    nav_text = navigation.read_text(encoding='utf-8')
    assert 'Guide_to_Power.html' in nav_text and 'developers/Civ13_MCP.html' in nav_text
    assert 'Guide_to_Resource_Extraction.html' in nav_text and 'Guide_to_Survival.html' in nav_text
    print(f'Checked {len(pages)} rendered pages and {links} local links including fragments')


if __name__ == '__main__':
    check()
