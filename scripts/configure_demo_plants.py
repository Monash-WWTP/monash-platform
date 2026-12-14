"""Create simulation plants for imported stations using labelled, unverified assumptions.

Names, coordinates and process labels come from the imported station records.
Capacity, equipment, influent, thresholds and factors are the demonstration
assumptions documented in docs/operations/local-monitoring-data.md. Existing
plants are never changed; replace assumptions through Administration > Plants.
"""
import argparse

from app.admin_schemas import PlantWrite
from app.db.models import Plant, Scenario
from app.db.platform import Account, Station
from app.db.session import SessionLocal
from app.schemas import ScenarioIn
from app.services.admin import save_plant

ASSUMED = "Demonstration assumption, not a plant record"
UNVERIFIED = "Applicability to this site is unverified"


def setup_actor(db):
    # Audit identity only: no identity provider issues this issuer, so nobody can sign in as it.
    key = {"issuer": "monash:server-setup", "subject": "initial-configuration"}
    actor = db.query(Account).filter_by(**key).first()
    if actor is None:
        actor = Account(**key, email="server-setup@monash.invalid", capabilities=[])
        db.add(actor)
        db.commit()
    return actor


def configure(db, code):
    station = db.get(Station, code)
    if station is None:
        raise SystemExit(f"Station {code} is not imported")
    if db.query(Plant).filter_by(code=code).first():
        return "exists, unchanged"
    source = station.payload
    view = save_plant(db, setup_actor(db), PlantWrite(
        code=code, name=source["name"], latitude=source["latitude"], longitude=source["longitude"],
        stp_type=source.get("stp_type") or "", status="unknown", capacity_mld=10,
        description="Demo assumptions: capacity, equipment, influent, thresholds and emission factors "
                    "are unverified placeholders. Only the name, location and process label are imported.",
        units=[{"unit_type": kind, "name": f"Assumed {kind}", "baseline_availability": 100}
               for kind in ("pump", "aeration", "clarifier")],
        configuration={
            "thresholds": [{"metric": metric, "value": value, "unit": "mg/L", "source": ASSUMED,
                            "applicability": UNVERIFIED}
                           for metric, value in (("bod", 50), ("cod", 200), ("tss", 100))],
            "emission_factors": {"ef_ch4": 0.0121, "ef_n2o": 0.0093, "ch4_unit": "kg CH4/kg BOD5",
                                 "n2o_unit": "kg N2O-N/kg N", "source": ASSUMED + " (generic factors)",
                                 "applicability": UNVERIFIED}},
        reason="Initial demonstration configuration for an imported station"))
    scenario = ScenarioIn(
        name="Demo assumptions baseline", horizon="3_months", is_baseline=True,
        forecast={"demand": "normal", "weather": "normal", "influent": {
            "flow": 6, "bod": 250, "cod": 520, "tss": 300, "ammonia": 30, "tkn": 40}},
        operating_parameters={"capacity_mld": 10})
    db.add(Scenario(plant_id=view["id"], name=scenario.name, horizon=scenario.horizon,
                    forecast=scenario.forecast.model_dump(mode="json"), maintenance=[],
                    operating_parameters=scenario.operating_parameters.model_dump(mode="json"),
                    is_baseline=True))
    db.commit()
    return "created with demonstration assumptions"


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--station", action="append", required=True)
    with SessionLocal() as session:
        for station_code in parser.parse_args().station:
            print(station_code, configure(session, station_code))
