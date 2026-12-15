"""Run a recommendation from explicit local JSON exports; no persistence/network."""
import argparse
from datetime import datetime

from .data import load_catalog, load_profiles, write_json
from .engine import Ranker


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--catalog", required=True)
    parser.add_argument("--profiles", required=True)
    parser.add_argument("--profile-id", required=True)
    parser.add_argument("--method", choices=("knowledge", "content", "hybrid"), default="hybrid")
    parser.add_argument("--top-k", type=int, default=5)
    parser.add_argument("--now", required=True, help="ISO timestamp with timezone")
    parser.add_argument("--output", required=True)
    parser.add_argument("--allow-synthetic", action="store_true")
    args = parser.parse_args()
    profiles = {p.profile_id: p for p in load_profiles(args.profiles)}
    if args.profile_id not in profiles:
        parser.error("Unknown profile ID")
    result = Ranker().rank(load_catalog(args.catalog), profiles[args.profile_id],
                           method=args.method, k=args.top_k,
                           now=datetime.fromisoformat(args.now),
                           allow_synthetic=args.allow_synthetic)
    write_json(args.output, result)
    print(f"{len(result)} recommendations -> {args.output}")


if __name__ == "__main__":
    main()
