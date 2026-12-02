import argparse
import sys


def main(argv=None):
    ap = argparse.ArgumentParser(prog="tapmap")
    sub = ap.add_subparsers(dest="cmd", required=True)
    sub.add_parser("fetch", help="download and verify Natural Earth files")
    g = sub.add_parser("generate", help="build the maps")
    g.add_argument("--style", choices=["realistic", "geometric", "all"], default="all")
    sub.add_parser("compare", help="build the comparison page")
    args = ap.parse_args(argv)
    if args.cmd == "fetch":
        from .geodata import fetch
        for name, path in fetch(["ne_50m_land", "ne_50m_lakes", "ne_10m_land"]).items():
            print(name, path)
    elif args.cmd == "generate":
        from .pipeline import generate
        generate(args.style)
    elif args.cmd == "compare":
        from .compare import main as compare_main
        compare_main()
    return 0


if __name__ == "__main__":
    sys.exit(main())
