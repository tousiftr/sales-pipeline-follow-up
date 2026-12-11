"""
Interactive SQL prompt for the sales_pipeline DuckDB database.

Run it from the sales_pipeline folder:

    ..\.venv\Scripts\python.exe -I tools\query.py

Then type SQL and press Enter. Examples:

    sql> show tables;
    sql> select * from fct_sales_pipeline_health limit 5;
    sql> \t                 -- list tables
    sql> \d fct_sales_pipeline_health   -- describe a table
    sql> \q                 -- quit

Multi-line is fine: keep typing; a statement runs when it ends with ';'.
Opens the database read-only, so you can't change anything by mistake.
"""
import os
import sys

try:
    import duckdb
except ImportError:
    sys.exit("duckdb is not installed in this Python. Use the project's venv:\n"
             "  ..\\.venv\\Scripts\\python.exe -I tools\\query.py")

DB = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
                  "sales_pipeline.duckdb")


def render(rel):
    """Print a DuckDB result as an aligned text table (no pandas/numpy needed)."""
    cols = rel.columns
    rows = rel.fetchall()
    if not rows:
        print("(0 rows)")
        return
    cells = [[("NULL" if v is None else str(v)) for v in row] for row in rows]
    widths = [len(c) for c in cols]
    for row in cells:
        for i, v in enumerate(row):
            widths[i] = max(widths[i], len(v))
    line = "  ".join(c.ljust(widths[i]) for i, c in enumerate(cols))
    print(line)
    print("  ".join("-" * widths[i] for i in range(len(cols))))
    for row in cells:
        print("  ".join(v.ljust(widths[i]) for i, v in enumerate(row)))
    print(f"({len(rows)} row{'s' if len(rows) != 1 else ''})")


def main():
    con = duckdb.connect(DB, read_only=True)
    print(f"Connected (read-only) to {DB}")
    print("Type SQL ending in ';'. Shortcuts: \\t tables, \\d <table> describe, \\q quit.\n")
    buf = ""
    while True:
        try:
            prompt = "sql> " if not buf else "...> "
            line = input(prompt)
        except (EOFError, KeyboardInterrupt):
            print()
            break

        stripped = line.strip()
        if not buf and stripped in ("\\q", "quit", "exit"):
            break
        if not buf and stripped in ("\\t", "\\tables"):
            line = ("select table_schema, table_name from information_schema.tables "
                    "order by 1, 2;")
            stripped = line
        if not buf and stripped.startswith("\\d "):
            line = f"describe {stripped[3:].strip()};"
            stripped = line

        buf += line + "\n"
        if ";" not in buf:
            continue  # keep reading until the statement is terminated

        sql = buf.strip().rstrip(";")
        buf = ""
        if not sql:
            continue
        try:
            render(con.sql(sql))
        except Exception as e:
            print(f"Error: {e}")
        print()

    con.close()
    print("Bye.")


if __name__ == "__main__":
    main()
