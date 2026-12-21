#!/usr/bin/env python3
import json, sys, os

profile_path = sys.argv[1]
if not os.path.exists(profile_path):
    print(f"ERROR: profile not found: {profile_path}", file=sys.stderr)
    sys.exit(1)

# Steam DLC IDs (numeric) — what a real Steam ownership ticket returns
STEAM_DLC_IDS = [
    "1659040",
    "1829580","1829581","1829582","1829583","1829584","1829585","1829586","1829587",
    "1829590","1829591","1829592","1829593","1829594","1829595","1829596",
    "1829600","1829601","1829602","1829603","1829604","1829605",
    "1843460","2184790","2184791","2475260","2828470","2973650",
    "3110360","3254350","3711140","3957470","4097630","4328240","4542910","4621250",
    "4911210","4944070","5235590","5235600","5494910"
]

# Peacock internal entitlement names — the game client checks these against the
# Entitlements field on each destination/mission to decide "Get Access" vs playable.
# On Windows the Patcher bypasses this check; on Mac we must supply them.
PEACOCK_ENTITLEMENTS = [
    # H1 locations
    "LOCATION_PARIS", "LOCATION_COASTALTOWN", "LOCATION_MARRAKECH",
    "LOCATION_BANGKOK", "LOCATION_COLORADO", "LOCATION_HOKKAIDO",
    # H2 locations
    "LOCATION_NEWZEALAND", "LOCATION_MIAMI", "LOCATION_COLOMBIA",
    "LOCATION_MUMBAI", "LOCATION_NORTHAMERICA", "LOCATION_NORTHSEA",
    # H2 expansion (New York, Haven Island) + sniper maps
    "H2_LEGACY_EXPANSION",
    "LOCATION_GREEDY", "LOCATION_OPULENT",
    "LOCATION_ROCKY", "LOCATION_AUSTRIA",
    "LOCATION_SALTY", "LOCATION_CAGED",
    # H3 locations
    "LOCATION_GOLDEN", "LOCATION_ANCESTRAL", "LOCATION_EDGY",
    "LOCATION_WET", "LOCATION_ELEGANT", "LOCATION_TRAPPED",
    # H1/H3 legacy + expansion packs
    "H1_LEGACY_EXPANSION", "H3_EXPANSION", "GOTY_PATIENT_ZERO",
    # Elusive targets
    "H3_ET_BAIJU", "H3_ET_BELLINI", "H3_ET_FILUR", "H3_ET_FRENCHMARTINI",
    "H3_ET_GREENTINI", "H3_ET_LAMBIC", "H3_ET_PENICILLIN",
    "H3_ET_PENICILLIN_ITEMS", "H3_ET_POMADA", "H3_ET_SAMBUCA",
    "H3_ET_SHAMROCK", "H3_ET_TOMORROWLAND",
    # DLC packs
    "H3_QUACK_PACK", "H3_SIGNATURE_PACK",
    "H3_VANITY_CONCRETEART", "H3_VANITY_EG04", "H3_VANITY_EG05",
    "H3_VANITY_EG06", "H3_VANITY_MAKESHIFTSCRAP", "H3_VANITY_SPORT",
]

# Epic catalog item IDs — used by Peacock's server-side filterAllowedContent for H3
EPIC_ENTITLEMENTS = [
    "06d4d61bbb774ca99c1661bee04fbde0", "2e4ad3e9aa9b4dcfa709b3f3b44cbf94",
    "a9b1afdd05584441aeec75ba230b2e54", "66246e4364134f4689da72e9c6731687",
    "4216cdf59dbc4f19af227be076520202", "8a690003855745e884d5040c6bc9ede8",
    "bc610b36c75442299edcbe99f6f0fb60", "5d06a6c6af9b4875b3530d5328f61287",
    "0b59243cb8aa420691b66be1ecbe68c0", "894d1e6771044f48a8fdde934b8e443a",
    "e698e1a4b63947b0bc9349a5ae2dc015", "391d08a543dc43a083eb50246916a291",
    "afa4b921503f43339c360d4b53910791", "6408de14f7dc46b9a33adcf6cbc4d159",
    "b4e2e682cecd42b3a7017ee4838b4593", "1dea1e39a8044a69b4020845afb4bd97",
    "feeac4b521734f22ae99e8ac55a5f896", "0e8632b4cdfb415e94291d97d727b98d",
    "3f9adc216dde44dda5e829f11740a0a2", "aece009ff59441c0b526f8aa69e24cfb",
    "dfe5aeb89976450ba1e0e2c208b63d33", "30107bff80024d1ab291f9cd3bac9fac",
    "9e936ed2507a473db6f53ad24d2da587", "0403062df0d347619c8dcf043c65c02e",
    "a3509775467d4d6a8a7adffe518dc204", "84a1a6fda4fb48afbb78ee9b2addd475",
    "08d2bc4d20754191b6c488541d2b4fa1", "a1e9a63fa4f3425aa66b9b8fa3c9cc35",
    "28455871cd0d4ffab52f557cc012ea5e", "9220c020262f420da06eb46a4b1ce86f",
    "6cdf07da030d4f66acd50eaf3cd234c7", "f04198e0ffcf49079b5ec77bb6b66891",
    "70a9afcc8de84b6ab0f2b45b2018559b", "256eeeb3d8044aa1840e1606d268e0b2",
    "04cb1b3e5b424308be25236f6bc1b2fb", "0047ddcd5e6846e881f1037c1416e3d9",
    "b135c766d25948c39d7dd316dbc4db53", "16bcef4f91674b00ba3d7f2d4f629cec",
    "d51a3a65928841d5b4cabad20a865006", "7b3bf47c436644ea8fea4f95317d431c",
    "d396d245e23a401b8422116db9026a27", "34cd5f9f19ab44cc8766089dab207bf0",
    "4bbcb2ba387642e694d3c9c9b74b4919", "87468ebe8a6e4fc98a4517ca8480d51a",
    "0a73eaedcac84bd28b567dbec764c5cb", "81aecb49a60b47478e61e1cbd68d63c5",
]

DLC_IDS = STEAM_DLC_IDS + PEACOCK_ENTITLEMENTS + EPIC_ENTITLEMENTS

with open(profile_path) as f:
    p = json.load(f)
p["Extensions"]["entP"] = DLC_IDS
with open(profile_path, "w") as f:
    json.dump(p, f)
print(f"OK: {len(DLC_IDS)} entitlements set")
