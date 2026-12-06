"""Idempotent daily load.

The run is parameterised by a logical date (never "now"), and it overwrites exactly
that date's partition. Re-running or backfilling a date is therefore the same operation.
"""

import argparse
import json
import os
from datetime import date

import boto3


def partition_key(layer: str, table: str, logical_date: date) -> str:
    return f"{layer}/{table}/dt={logical_date.isoformat()}/part-0000.json"


def run(s3, bucket: str, logical_date: date, records: list[dict]) -> str:
    """Write the records for one logical date; same input gives the same object."""
    key = partition_key("bronze", "events", logical_date)
    body = "\n".join(json.dumps(r, sort_keys=True) for r in records)
    s3.put_object(Bucket=bucket, Key=key, Body=body.encode())
    return key


def make_client():
    # Endpoint is only set locally (LocalStack). In AWS, credentials come from the
    # environment's role, never from keys in code.
    return boto3.client("s3", endpoint_url=os.environ.get("AWS_ENDPOINT_URL"))


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--logical-date", type=date.fromisoformat, required=True)
    parser.add_argument("--bucket", required=True)
    args = parser.parse_args()
    sample = [{"event_id": i, "logical_date": args.logical_date.isoformat()} for i in range(3)]
    print(run(make_client(), args.bucket, args.logical_date, sample))


if __name__ == "__main__":
    main()
