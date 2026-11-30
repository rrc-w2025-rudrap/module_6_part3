import os
import time
from datetime import datetime, timezone

from pymongo import MongoClient, ReplaceOne
from pymongo.errors import PyMongoError


def sync_once(source, destination):
    batch = []
    for user in source.users.find({}, {"transactions": 1}):
        report = {"_id": user["_id"], "transactions": user.get("transactions", [])}
        batch.append(ReplaceOne({"_id": user["_id"]}, report, upsert=True))
        if len(batch) == 500:
            destination.users.bulk_write(batch, ordered=False)
            batch.clear()
    if batch:
        destination.users.bulk_write(batch, ordered=False)


def main():
    interval = int(os.environ.get("INTERVAL_SECONDS", "5"))
    with MongoClient(os.environ["SRC_URI"], serverSelectionTimeoutMS=5000) as source:
        with MongoClient(os.environ["DEST_URI"], serverSelectionTimeoutMS=5000) as destination:
            while True:
                try:
                    sync_once(
                        source[os.environ["SRC_DB"]], destination[os.environ["DEST_DB"]]
                    )
                    print(f"[syncer] Sync complete at {datetime.now(timezone.utc).isoformat()}", flush=True)
                except PyMongoError as error:
                    print(f"[syncer] Sync failed: {type(error).__name__}", flush=True)
                time.sleep(interval)


if __name__ == "__main__":
    main()
