from datetime import date

import boto3
import pytest
from moto import mock_aws

from dataplat.load_daily import partition_key, run

BUCKET = "test-bronze"


@pytest.fixture
def s3():
    with mock_aws():
        client = boto3.client("s3", region_name="us-east-1")
        client.create_bucket(Bucket=BUCKET)
        yield client


def test_partition_key_uses_logical_date():
    assert partition_key("bronze", "events", date(2026, 12, 1)) == (
        "bronze/events/dt=2026-12-01/part-0000.json"
    )


def test_rerun_is_idempotent(s3):
    records = [{"event_id": 1}, {"event_id": 2}]
    run(s3, BUCKET, date(2026, 12, 1), records)
    run(s3, BUCKET, date(2026, 12, 1), records)
    keys = [o["Key"] for o in s3.list_objects_v2(Bucket=BUCKET)["Contents"]]
    assert keys == ["bronze/events/dt=2026-12-01/part-0000.json"]


def test_rerun_replaces_partition_content(s3):
    run(s3, BUCKET, date(2026, 12, 1), [{"event_id": 1}])
    key = run(s3, BUCKET, date(2026, 12, 1), [{"event_id": 9}])
    body = s3.get_object(Bucket=BUCKET, Key=key)["Body"].read().decode()
    assert '"event_id": 9' in body and '"event_id": 1' not in body
