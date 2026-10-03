"""Builds the UI icons from game-icons.net (CC BY 3.0) in our style.
  art/icons/<name>.svg        – badge: dark red rounded square, gold rim, cream glyph (HUD, buttons, tiles)
  art/icons/glyph/<name>.svg  – plain dark glyph for light backgrounds
  art/icons/good_<id>.svg     – badges tinted by good colour
Sources are cached in art/icons/source/ (downloaded once from github.com/game-icons/icons).
Run from the project folder:  python3 tools/generate_icons.py
"""
import os, re, urllib.request

ICONS = {  # our name: game-icons path
    "factory": "delapouite/factory.svg", "machines": "lorc/gears.svg", "raw": "delapouite/mine-truck.svg",
    "consumer": "delapouite/shopping-bag.svg", "arms": "sbed/ammo-box.svg", "rifle": "sbed/rifle.svg",
    "lignite": "delapouite/coal-wagon.svg", "hard_coal": "delapouite/coal-pile.svg", "iron_ore": "lorc/mining.svg",
    "oil": "delapouite/oil-pump.svg", "gas": "carl-olsen/flame.svg", "copper": "delapouite/wire-coil.svg",
    "potash": "delapouite/fertilizer-bag.svg", "cotton": "delapouite/cotton-flower.svg",
    "coffee": "delapouite/coffee-beans.svg", "timber": "delapouite/wood-pile.svg", "alumina": "lorc/metal-bar.svg",
    "uranium": "lorc/radioactive.svg", "income": "delapouite/money-stack.svg", "growth": "delapouite/growth.svg",
    "satisfaction": "lorc/cheerful.svg", "loyalty": "delapouite/hammer-sickle.svg", "budget": "delapouite/bank.svg",
    "debt": "delapouite/pay-money.svg", "debt_ratio": "delapouite/chart.svg", "politburo": "delapouite/star-flag.svg",
    "moscow": "caro-asercion/clock-tower.svg", "modernisation": "lorc/cog.svg", "tension": "delapouite/missile-launcher.svg",
    "population": "delapouite/person.svg", "logistics": "delapouite/steam-locomotive.svg", "pollution": "delapouite/chimney.svg",
    "trade": "delapouite/cargo-ship.svg", "foreign": "lorc/globe.svg", "economy": "delapouite/chart.svg",
    "resources": "delapouite/mining-helmet.svg", "border": "lorc/barbed-wire.svg", "defence": "lorc/battle-tank.svg",
    "housing": "delapouite/house.svg", "laws": "lorc/scroll-unfurled.svg", "members": "delapouite/podium.svg",
    "industry": "delapouite/factory.svg", "map": "lorc/compass.svg", "crate": "delapouite/cargo-crate.svg",
}
BASE = "https://raw.githubusercontent.com/game-icons/icons/master/"
RED, RIM, CREAM, INK = "#8e1b1b", "#d9a441", "#f3e6c4", "#2b2521"
GOODS = {"good_MACH": "#1c4f93", "good_RAW": "#5d4033", "good_CONS": "#c75a00", "good_ARMS": "#4a5a2a"}
GOOD_ICON = {"good_MACH": "machines", "good_RAW": "raw", "good_CONS": "consumer", "good_ARMS": "arms"}


def glyph_paths(svg: str) -> str:
    # drop the black background square, keep the glyph paths
    paths = re.findall(r'<path[^>]*\bd="([^"]+)"', svg)
    return "".join('<path d="%s"/>' % d for d in paths if not d.startswith("M0 0h512v512H0z"))


def badge(paths: str, bg: str) -> str:
    return ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512" width="128" height="128">'
            '<rect x="12" y="12" width="488" height="488" rx="70" fill="%s" stroke="%s" stroke-width="20"/>'
            '<g transform="translate(88 88) scale(0.656)" fill="%s">%s</g></svg>' % (bg, RIM, CREAM, paths))


def glyph(paths: str, color: str) -> str:
    return ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512" width="128" height="128">'
            '<g fill="%s">%s</g></svg>' % (color, paths))


def main():
    os.makedirs("art/icons/glyph", exist_ok=True)
    authors = set()
    cache = {}
    for name, path in ICONS.items():
        src = "art/icons/source/" + path.replace("/", "__")
        if not os.path.exists(src):
            urllib.request.urlretrieve(BASE + path, src)
        cache[name] = glyph_paths(open(src).read())
        authors.add(path.split("/")[0])
        open("art/icons/%s.svg" % name, "w").write(badge(cache[name], RED))
        open("art/icons/glyph/%s.svg" % name, "w").write(glyph(cache[name], INK))
    for name, col in GOODS.items():
        open("art/icons/%s.svg" % name, "w").write(badge(cache[GOOD_ICON[name]], col))
    open("art/icons/CREDITS.md", "w").write(
        "# Icon credits\nIcons from https://game-icons.net (CC BY 3.0), recoloured and framed for this game.\n"
        "Authors: " + ", ".join(sorted(authors)) + ".\nLicense: https://creativecommons.org/licenses/by/3.0/\n\n"
        + "\n".join("- %s: %s" % (k, v) for k, v in ICONS.items()) + "\n")
    print(len(ICONS), "icons,", len(GOODS), "good badges, authors:", ", ".join(sorted(authors)))


if __name__ == "__main__":
    main()
