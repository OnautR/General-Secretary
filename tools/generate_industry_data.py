"""Generates data/regions.json, data/factories.json and data/resources.json.
All numbers are rough design values ("sehr grob ungefähr"), not historical statistics.
Run from the project folder:  python3 tools/generate_industry_data.py
"""
import json

GO_1970 = 278.08          # gross output 1970, bn M
WORKFORCE_1970 = 8200.0   # employed persons, thousand (approximate)
INDUSTRY_WORKERS = 2300.0 # workers in the listed works: each work stands for its whole branch (approximate)

# ---------------- regions and Bezirke ----------------
REGIONS = [  # id, name, population 1970 (m), centroid, pollution base
    ("BER", "Berlin", 1.09, [13.40, 52.52], 10), ("KUE", "Coast", 2.08, [12.30, 53.80], 5),
    ("BRB", "Brandenburg", 1.80, [12.75, 52.85], 8), ("LAU", "Lusatia", 0.86, [14.20, 51.70], 20),
    ("CHE", "Chemical triangle", 3.23, [11.90, 51.80], 25), ("SAX", "Saxony", 5.39, [12.90, 51.00], 15),
    ("THU", "Thuringia", 2.55, [11.10, 50.80], 10)]
BEZIRKE = [  # id, name, region, centroid
    ("BER", "Berlin (Ost)", "BER", [13.40, 52.52]), ("ROS", "Rostock", "KUE", [12.10, 54.09]),
    ("SCH", "Schwerin", "KUE", [11.41, 53.63]), ("NBG", "Neubrandenburg", "KUE", [13.26, 53.56]),
    ("POT", "Potsdam", "BRB", [12.90, 52.60]), ("FFO", "Frankfurt (Oder)", "BRB", [14.30, 52.60]),
    ("COT", "Cottbus", "LAU", [14.33, 51.76]), ("MAG", "Magdeburg", "CHE", [11.63, 52.30]),
    ("HAL", "Halle", "CHE", [11.97, 51.48]), ("LEI", "Leipzig", "SAX", [12.40, 51.30]),
    ("DRE", "Dresden", "SAX", [13.74, 51.05]), ("KMS", "Karl-Marx-Stadt", "SAX", [12.80, 50.70]),
    ("ERF", "Erfurt", "THU", [11.03, 51.05]), ("GER", "Gera", "THU", [11.90, 50.75]),
    ("SUH", "Suhl", "THU", [10.60, 50.60])]
# Bezirk population 1970 (m, before scaling to the region total) and local pollution offset
BEZIRK_POP = {"BER": 1.086, "ROS": 0.857, "SCH": 0.595, "NBG": 0.632, "POT": 1.126, "FFO": 0.689, "COT": 0.863, "MAG": 1.297,
              "HAL": 1.929, "LEI": 1.47, "DRE": 1.873, "KMS": 2.0, "ERF": 1.257, "GER": 0.737, "SUH": 0.553}
BEZIRK_POLLUTION = {"HAL": 8, "LEI": 6, "COT": 4, "KMS": 3, "BER": 0, "MAG": -4, "DRE": 0, "SCH": -2, "NBG": -3, "ROS": 0,
                    "POT": 0, "FFO": 3, "ERF": 0, "GER": 2, "SUH": -2}

# ---------------- resources ----------------
# id, name, unit, 1970 market lot, RGW extra-contract price (bn XTR per unit), severity default
RESOURCES = [
    ("lignite", "Lignite", "Mt", 5.0, 0.004), ("hard_coal", "Hard coal & coke", "Mt", 0.5, 0.020),
    ("iron_ore", "Iron ore", "Mt", 0.5, 0.012), ("oil", "Crude oil", "Mt", 1.0, 0.040),
    ("gas", "Natural gas", "bn m³", 0.5, 0.030), ("copper", "Copper", "kt", 5.0, 0.0015),
    ("potash", "Potash", "Mt", 0.5, 0.030),
    # imported raw materials and the uranium the SDAG Wismut delivers to the Soviet Union
    ("cotton", "Cotton", "kt", 5.0, 0.0016), ("coffee", "Raw coffee", "kt", 2.0, 0.004),
    ("timber", "Pulp & timber", "Mt", 0.1, 0.25), ("alumina", "Alumina & aluminium", "kt", 5.0, 0.0016),
    ("uranium", "Uranium", "t", 25.0, 0.00025)]

# Deposits: id, name, resource, bezirk, max extraction per year (≈3× 1970 so it only binds after expansions), reserves
DEPOSITS = [
    ("LAUSITZ", "Lusatian lignite field", "lignite", "COT", 480.0, 15000.0),
    ("MITTELDT", "Central German lignite field", "lignite", "LEI", 300.0, 9000.0),
    ("ZWICKAU", "Zwickau–Oelsnitz hard coal", "hard_coal", "KMS", 4.5, 30.0),
    ("SCHMIEDEFELD", "Thuringian iron ore", "iron_ore", "SUH", 0.9, 12.0),
    ("ALTMARK", "Altmark natural gas", "gas", "MAG", 12.0, 150.0),
    ("MANSFELD_CU", "Mansfeld copper shale", "copper", "HAL", 75.0, 600.0),
    ("WERRA", "Werra potash", "potash", "SUH", 4.8, 150.0),
    ("ZIELITZ_K", "Zielitz potash", "potash", "MAG", 2.4, 150.0),
    ("WISMUT_U", "Ronneburg & Erzgebirge uranium", "uranium", "GER", 10500.0, 120000.0)]

# ---------------- Kombinate ----------------
# id, name, good, sector, modernisation_gain, critical inputs
KOMBINATE = [
    ("STEEL", "Steel combine", "RAW", "metallurgy", 0.9, ["iron_ore", "hard_coal"]),
    ("REFINERY", "Petrochemical combine Schwedt", "RAW", "refinery", 0.8, ["oil"]),
    ("CHEMICALS", "Chemical combine Leuna–Buna–Bitterfeld", "RAW", "chemicals", 1.0, ["oil", "lignite", "gas"]),
    ("ENERGY", "Lignite & energy combine", "RAW", "energy", 0.7, []),
    ("HARDCOAL", "Hard coal Zwickau–Oelsnitz", "RAW", "mining", 0.6, []),
    ("GAS", "Natural gas Salzwedel", "RAW", "mining", 0.8, []),
    ("COPPER", "Mansfeld copper combine", "RAW", "mining", 0.7, []),
    ("POTASH", "Potash combine", "RAW", "mining", 0.7, []),
    ("URANIUM", "SDAG Wismut", "RAW", "mining", 0.6, []),
    ("HEAVY", "Heavy machinery & power engineering", "MACH", "machinery", 1.1, ["copper"]),
    ("TOOLS", "Machine tools combine", "MACH", "machinery", 1.2, ["copper"]),
    ("ELECTRONICS", "Robotron electronics combine", "MACH", "electronics", 1.4, ["copper"]),
    ("OPTICS", "Carl Zeiss Jena", "MACH", "precision", 1.4, []),
    ("SHIPS", "Shipbuilding combine", "MACH", "shipbuilding", 1.0, []),
    ("CARS", "IFA passenger cars", "CONS", "vehicles", 1.1, ["copper"]),
    ("TEXTILES", "Textile & clothing combine", "CONS", "textiles", 0.8, ["cotton"]),
    ("LIGHTING", "Narva lighting", "CONS", "electrical", 1.1, ["copper"]),
    ("FILM", "ORWO photochemicals", "CONS", "chemicals", 1.0, []),
    ("FOOD", "Fish & food combine", "CONS", "food", 0.8, []),
    ("ARMS", "Arms & ammunition combine", "ARMS", "arms", 1.1, ["copper"])]

# ---------------- sites (works) ----------------
# id, name, kombinat, bezirk, share of 1970 gross output, relative workforce (scaled to INDUSTRY_WORKERS), coords, pollution 1–5, extracts {resource: 1970 amount}, deposit
SITES = [
    ("EKO", "EKO steel works Eisenhüttenstadt", "STEEL", "FFO", 0.030, 10, [14.64, 52.15], 3, None, None),
    ("BRB_STEEL", "Steel works Brandenburg/Hennigsdorf", "STEEL", "POT", 0.020, 15, [12.55, 52.41], 3, None, None),
    ("MAXHUETTE", "Maxhütte Unterwellenborn", "STEEL", "GER", 0.010, 6, [11.43, 50.65], 4, {"iron_ore": 0.3}, "SCHMIEDEFELD"),
    ("PCK", "PCK refinery Schwedt", "REFINERY", "FFO", 0.035, 7, [14.28, 53.06], 3, None, None),
    ("LEUNA", "Leuna works", "CHEMICALS", "HAL", 0.050, 30, [12.02, 51.32], 5, None, None),
    ("BUNA", "Buna & Bitterfeld chemicals", "CHEMICALS", "HAL", 0.040, 40, [12.10, 51.50], 5, None, None),
    ("LIGNITE", "Lusatian lignite & power (Schwarze Pumpe)", "ENERGY", "COT", 0.040, 40, [14.35, 51.53], 5, {"lignite": 160.0}, "LAUSITZ"),
    ("LIGNITE_MID", "Central German lignite (Espenhain/Böhlen)", "ENERGY", "LEI", 0.020, 25, [12.45, 51.20], 5, {"lignite": 101.0}, "MITTELDT"),
    ("HARDCOAL", "Zwickau–Oelsnitz collieries", "HARDCOAL", "KMS", 0.004, 8, [12.62, 50.72], 3, {"hard_coal": 1.5}, "ZWICKAU"),
    ("GAS", "Salzwedel gas field", "GAS", "MAG", 0.003, 3, [11.15, 52.85], 2, {"gas": 1.0}, "ALTMARK"),
    ("MANSFELD", "Mansfeld copper", "COPPER", "HAL", 0.015, 20, [11.45, 51.59], 4, {"copper": 25.0}, "MANSFELD_CU"),
    ("KALI", "Potash Werra (Merkers)", "POTASH", "SUH", 0.010, 12, [10.12, 50.82], 3, {"potash": 1.6}, "WERRA"),
    ("ZIELITZ", "Potash Zielitz", "POTASH", "MAG", 0.004, 4, [11.67, 52.29], 3, {"potash": 0.8}, "ZIELITZ_K"),
    ("WISMUT", "Wismut uranium mines Ronneburg & Aue", "URANIUM", "GER", 0.006, 10, [12.18, 50.86], 4, {"uranium": 3500.0}, "WISMUT_U"),
    ("BORSIG", "Bergmann-Borsig power engineering", "HEAVY", "BER", 0.015, 8, [13.30, 52.58], 1, None, None),
    ("SKET", "SKET heavy machinery Magdeburg", "HEAVY", "MAG", 0.025, 15, [11.63, 52.13], 2, None, None),
    ("HECKERT", "Machine tools Karl-Marx-Stadt", "TOOLS", "KMS", 0.030, 20, [12.92, 50.83], 2, None, None),
    ("ROBOTRON", "Robotron Dresden", "ELECTRONICS", "DRE", 0.025, 30, [13.74, 51.05], 1, None, None),
    ("ZEISS", "Carl Zeiss Jena", "OPTICS", "GER", 0.020, 35, [11.59, 50.93], 1, None, None),
    ("WARNOW", "Warnow & Neptun shipyards", "SHIPS", "ROS", 0.020, 15, [12.08, 54.15], 1, None, None),
    ("SACHSENRING", "Sachsenring Zwickau (Trabant)", "CARS", "KMS", 0.020, 10, [12.50, 50.72], 2, None, None),
    ("AWE", "Automobile works Eisenach (Wartburg)", "CARS", "ERF", 0.015, 8, [10.32, 50.97], 2, None, None),
    ("TEXTIL_CB", "Cottbus textile works", "TEXTILES", "COT", 0.015, 10, [14.33, 51.76], 1, None, None),
    ("SAX_TEXTILE", "Saxon textile & clothing works", "TEXTILES", "KMS", 0.040, 60, [12.70, 50.80], 1, None, None),
    ("NARVA", "Narva lamp works Berlin", "LIGHTING", "BER", 0.015, 10, [13.45, 52.51], 1, None, None),
    ("ORWO", "ORWO film works Wolfen", "FILM", "HAL", 0.010, 15, [12.27, 51.66], 3, None, None),
    ("ROSTOCK_FOOD", "Rostock fish & food", "FOOD", "ROS", 0.015, 10, [12.10, 54.09], 1, None, None),
    ("SUHL_ARMS", "Ernst Thälmann arms works Suhl", "ARMS", "SUH", 0.004, 6, [10.69, 50.61], 2, None, None),
    ("SCHOENEBECK", "Explosives & ammunition works Schönebeck", "ARMS", "MAG", 0.003, 5, [11.73, 52.02], 4, None, None)]

# ---------------- 1970 resource demand (targets) ----------------
# resource -> {kombinat or "REST": amount}; "OTHERS" = spread over all other sites by output
DEMAND_1970 = {
    "lignite": {"CHEMICALS": 60.0, "STEEL": 10.0, "REST": 90.0, "OTHERS": 95.0},
    "hard_coal": {"STEEL": 4.0, "REST": 3.0},
    "iron_ore": {"STEEL": 3.5},
    "oil": {"REFINERY": 9.0, "CHEMICALS": 3.0},
    "gas": {"CHEMICALS": 1.5, "REST": 1.0},
    "copper": {"HEAVY": 8.0, "TOOLS": 8.0, "ELECTRONICS": 10.0, "CARS": 5.0, "LIGHTING": 4.0, "ARMS": 2.0},
    "potash": {"REST": 0.7},
    "cotton": {"TEXTILES": 100.0},
    "coffee": {"FOOD": 60.0},
    "timber": {"REST": 1.5, "TEXTILES": 0.3, "FILM": 0.1},
    "alumina": {"CARS": 25.0, "ELECTRONICS": 10.0, "HEAVY": 10.0, "LIGHTING": 5.0}}


def main():
    site_share = sum(s[4] for s in SITES)
    wscale = INDUSTRY_WORKERS / sum(s[5] for s in SITES)   # relative sizes above, scaled to the branch workforce
    site_workers = INDUSTRY_WORKERS
    pop = sum(r[2] for r in REGIONS)
    bz_region = {b[0]: b[2] for b in BEZIRKE}
    sites = []
    for sid, name, kom, bz, share, wk, co, pol, ext, dep in SITES:
        out = share * GO_1970
        sites.append({"id": sid, "name": name, "kombinat": kom, "bezirk": bz, "region": bz_region[bz],
                      "good": next(k[2] for k in KOMBINATE if k[0] == kom), "share_1970": share, "workers": round(wk * wscale, 1),
                      "coords": co, "pollution": pol, "upgradable": True,
                      "extracts": {r: round(a / out, 6) for r, a in ext.items()} if ext else {}, "deposit": dep})
    first_bz = {r[0]: next(b[0] for b in BEZIRKE if b[2] == r[0]) for r in REGIONS}
    for rid, rname, rpop, cen, _ in REGIONS:
        sites.append({"id": "REST_" + rid, "name": "Agriculture, construction & services – " + rname, "kombinat": "REST",
                      "bezirk": first_bz[rid], "region": rid, "good": None,
                      "share_1970": round((1 - site_share) * rpop / pop, 9),
                      "workers": round((WORKFORCE_1970 - site_workers) * rpop / pop, 1),
                      "coords": cen, "pollution": 1, "upgradable": False, "extracts": {}, "deposit": None})
    sites[-1]["share_1970"] = round(sites[-1]["share_1970"] + 1 - sum(s["share_1970"] for s in sites), 12)

    # input coefficients per Kombinat (resource units per bn M of output)
    out_by_kom = {}
    for s in sites:
        out_by_kom[s["kombinat"]] = out_by_kom.get(s["kombinat"], 0.0) + s["share_1970"] * GO_1970
    inputs = {k: {} for k in out_by_kom}
    for res, parts in DEMAND_1970.items():
        named = [k for k in parts if k not in ("OTHERS",)]
        for k in named:
            inputs[k][res] = round(parts[k] / out_by_kom[k], 6)
        if "OTHERS" in parts:
            others = [k for k in out_by_kom if k not in named]
            tot = sum(out_by_kom[k] for k in others)
            for k in others:
                inputs[k][res] = round(parts["OTHERS"] / tot, 6)
    kombinate = []
    for kid, name, good, sector, gain, crit in KOMBINATE:
        kombinate.append({"id": kid, "name": name, "good": good, "sector": sector, "modernisation_gain": gain,
                          "inputs": inputs.get(kid, {}), "critical": crit})
    kombinate.append({"id": "REST", "name": "Residual economy", "good": None, "sector": "other", "modernisation_gain": 1.0,
                      "inputs": inputs["REST"], "critical": []})

    json.dump({"_note": "Kombinate = organisations (one good, own inputs and modernisation gain). Sites = works with Bezirk, coordinates and workforce (thousand). share_1970 = share of 1970 gross output. extracts = resource units per bn M of output. All values rough design numbers.",
               "kombinate": kombinate, "factories": sites},
              open("data/factories.json", "w"), indent=1, ensure_ascii=False)
    json.dump({"_note": "Regions group Bezirke. Population in million (approximate, 1970). centroid = [lon, lat]. See docs/MAP_INTERFACE.md for geometry.",
               "regions": [{"id": r[0], "name": r[1], "population_1970": r[2], "centroid": r[3], "pollution_base": r[4],
                            "bezirke": [b[0] for b in BEZIRKE if b[2] == r[0]]} for r in REGIONS],
               "bezirke": [{"id": b[0], "name": b[1], "region": b[2], "centroid": b[3],
                            "population_1970": round(BEZIRK_POP[b[0]] * next(r[2] for r in REGIONS if r[0] == b[2])
                                                     / sum(BEZIRK_POP[x[0]] for x in BEZIRKE if x[2] == b[2]), 4),
                            "pollution_offset": BEZIRK_POLLUTION[b[0]]} for b in BEZIRKE]},
              open("data/regions.json", "w"), indent=1, ensure_ascii=False)
    json.dump({"_note": "Resources. Deposits belong to a Bezirk. Plan imports (RGW contracts) cover the 1970 deficit and grow with the economy; extra needs are bought on RGW contract terms up to extra_contract_share of demand, the rest is a shortage that cuts output of consuming works.",
               "resources": [{"id": r[0], "name": r[1], "unit": r[2], "lot": r[3], "contract_price_xtr": r[4]} for r in RESOURCES],
               "deposits": [{"id": d[0], "name": d[1], "resource": d[2], "bezirk": d[3], "capacity": d[4], "reserves": d[5]} for d in DEPOSITS],
               "extra_contract_share": 0.15, "stock_cap_share": 0.25, "noncritical_severity": 0.3},
              open("data/resources.json", "w"), indent=1, ensure_ascii=False)
    # report
    for res in DEMAND_1970:
        prod = sum(s["extracts"].get(res, 0) * s["share_1970"] * GO_1970 for s in sites)
        dem = sum(inputs[s["kombinat"]].get(res, 0) * s["share_1970"] * GO_1970 for s in sites)
        print(f"{res:10} production {prod:8.2f}  demand {dem:8.2f}  plan import {max(0, dem - prod):7.2f}")
    print("sites", len(sites), "share", round(sum(s['share_1970'] for s in sites), 9), "workers", round(sum(s['workers'] for s in sites)))


if __name__ == "__main__":
    main()
