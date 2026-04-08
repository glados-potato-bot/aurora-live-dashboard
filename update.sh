#!/bin/bash
# Updates aurora-dashboard/data.json from NOAA Space Weather API

DATA_FILE="/home/openclaw/.openclaw/workspace/aurora-dashboard/data.json"

python3 << 'PYEOF'
import json
import urllib.request
import datetime

def fetch_noaa(url):
    try:
        with urllib.request.urlopen(url, timeout=10) as r:
            data = json.loads(r.read())
            # Some NOAA endpoints return array-of-arrays with header row
            if data and isinstance(data[0], list):
                header = data[0]
                return data[1:]
            return data
    except Exception as e:
        print(f"Error fetching {url}: {e}")
        return None

def get_val(row, idx, default=0.0):
    try:
        return float(row[idx])
    except:
        return default

# Fetch Kp index
kp_raw = fetch_noaa("https://services.swpc.noaa.gov/products/noaa-planetary-k-index.json")
kp_list = kp_raw if isinstance(kp_raw, list) else []

# Fetch Kp forecast
kpfc_raw = fetch_noaa("https://services.swpc.noaa.gov/products/noaa-planetary-k-index-forecast.json")
kpfc_list = kpfc_raw if isinstance(kpfc_raw, list) else []

# Fetch magnetic field
mag_raw = fetch_noaa("https://services.swpc.noaa.gov/products/solar-wind/mag-5-minute.json")
mag_list = mag_raw if isinstance(mag_raw, list) else []

# Fetch plasma
plasma_raw = fetch_noaa("https://services.swpc.noaa.gov/products/solar-wind/plasma-5-minute.json")
plasma_list = plasma_raw if isinstance(plasma_raw, list) else []

if not kp_list:
    print("ERROR: No KP data")
    exit(1)

# Latest Kp - handle both dict and list formats
last_kp = kp_list[-1]
if isinstance(last_kp, dict):
    kp_current = float(last_kp.get('Kp', 0))
    kp_observed = last_kp.get('time_tag', '')
else:
    kp_current = get_val(last_kp, 1)
    kp_observed = str(last_kp[0]) if len(last_kp) > 0 else ''

# Kp label
if kp_current >= 8: kp_label, kp_color = "G5 - Extreme", "#9C27B0"
elif kp_current >= 7: kp_label, kp_color = "G4 - Severe", "#FF5722"
elif kp_current >= 6: kp_label, kp_color = "G3 - Strong", "#FF9800"
elif kp_current >= 5: kp_label, kp_color = "G2 - Moderate", "#FFEB3B"
elif kp_current >= 4: kp_label, kp_color = "G1 - Minor", "#CDDC39"
elif kp_current >= 3: kp_label, kp_color = "G0 - Quiet", "#8BC34A"
else: kp_label, kp_color = "G0 - Inactive", "#4CAF50"

# Forecast
forecast = []
for entry in kpfc_list:
    if isinstance(entry, dict):
        obs = entry.get('observed', '')
        if obs in ('observed', 'derived'): continue
        kp_val = float(entry.get('kp', 0))
        time_tag = entry.get('time_tag', '')
    else:
        kp_val = get_val(entry, 1)
        time_tag = str(entry[0]) if len(entry) > 0 else ''
    if time_tag and kp_val > 0:
        forecast.append({"time": time_tag, "kp": kp_val})
    if len(forecast) >= 6: break

# Solar wind
wind_speed, wind_density, bz, bt = 400.0, 2.0, 0.0, 0.0
if plasma_list:
    row = plasma_list[-1]
    if isinstance(row, list):
        wind_speed = get_val(row, 2)
        wind_density = get_val(row, 1)
    elif isinstance(row, dict):
        wind_speed = float(row.get('speed', 400))
        wind_density = float(row.get('density', 2))

if mag_list:
    row = mag_list[-1]
    if isinstance(row, list):
        bz = get_val(row, 3)  # bz_gsm
        bt = get_val(row, 6)  # bt
    elif isinstance(row, dict):
        bz = float(row.get('bz_gsm', 0))
        bt = float(row.get('bt', 0))

result = {
    "kp": {"current": round(kp_current, 2), "label": kp_label, "color": kp_color, "observed": kp_observed},
    "solarWind": {"speed": round(wind_speed, 1), "density": round(wind_density, 2), "bz": round(bz, 2), "bt": round(bt, 2)},
    "forecast": forecast,
    "lastUpdate": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
}

with open("/home/openclaw/.openclaw/workspace/aurora-dashboard/data.json", "w") as f:
    json.dump(result, f, indent=2)

print(f"Aurora updated: KP={kp_current}, Wind={wind_speed} km/s, Bz={bz} nT")
PYEOF
