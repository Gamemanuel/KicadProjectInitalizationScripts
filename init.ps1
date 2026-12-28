# Usage: .\init.ps1 [target-dir]
param([string]$Target = ".")

$ErrorActionPreference = 'Stop'

New-Item -Path $Target -ItemType Directory -Force | Out-Null
$root = (Resolve-Path $Target).Path

"hardware/lib", "software" | ForEach-Object {
    New-Item -ItemType Directory -Path (Join-Path $root $_) -Force | Out-Null
}

# Create a file (empty if no content). Existing files are left alone.
function New-File([string]$path, [string]$content = "") {
    $full = Join-Path $root $path
    if (Test-Path $full) {
        Write-Host "Skipping existing file: $full"
        return
    }
    if ($content) { $content += "`n" }
    [IO.File]::WriteAllText($full, $content)
    Write-Host "Creating file: $full"
}

# Create the new files
New-File "hardware/lcsc.csv" "Name,LCSC ID,Description,Designator,Quantity"

New-File "hardware/lcsc.py" @'
import argparse
import csv
import os
import re
import shutil
import subprocess
import sys

# Accepted header names (case, spaces and punctuation are ignored)
ID_HEADERS = {
    "lcsc", "lcscid", "lcscpn", "lcscpart", "lcscpartno", "lcscpartnumber",
    "jlcpcbpart", "jlcpcbpartnumber", "jlcpcbpartoptional", "supplierpart",
}

def normalize(text):
    return "".join(ch for ch in text.lower() if ch.isalnum())

def find_id_column(rows):
    for row_num, row in enumerate(rows):
        for col, cell in enumerate(row):
            if normalize(cell) in ID_HEADERS:
                return col, row_num + 1  # data starts below the header

    # No header: accept a plain list of IDs
    if all(re.fullmatch(r"\s*[Cc]\d+\s*", row[0]) for row in rows):
        return 0, 0

    raise ValueError("No LCSC ID column found. Add your header name to ID_HEADERS.")

def read_lcsc_ids(path):
    with open(path, "r", encoding="utf-8-sig", newline="") as f:
        rows = [
            row for row in csv.reader(f)
            if any(cell.strip() for cell in row) and not row[0].lstrip().startswith("#")
        ]
    if not rows:
        return []

    col, start = find_id_column(rows)

    ids = []
    for row in rows[start:]:
        value = row[col].strip().upper() if col < len(row) else ""
        if re.fullmatch(r"C\d+", value):
            ids.append(value)
        elif value:
            print(f"Skipping non-LCSC value: {value}")
    return list(dict.fromkeys(ids))  # remove duplicates, keep order

def read_existing_ids(output_dir):
    # easyeda2kicad stores each symbol's ID in an "LCSC Part" property
    lib_path = f"{output_dir}.kicad_sym"
    if not os.path.isfile(lib_path):
        return set()
    with open(lib_path, "r", encoding="utf-8") as f:
        return set(re.findall(r'"LCSC Part"\s+"(C\d+)"', f.read()))

def run_easyeda2kicad_from_file(input_file, output_dir="./lib/lcsc", python_exec="python", force=False):
    input_file = os.path.expanduser(input_file)
    output_dir = os.path.expanduser(output_dir)
    python_exec = python_exec or "python"

    if not os.path.isfile(input_file):
        print(f"Error: File not found: {input_file}")
        return 2

    # If a simple name was provided, check PATH; if an absolute path, check that file exists.
    found = shutil.which(python_exec) if os.path.basename(python_exec) == python_exec else os.path.exists(python_exec)
    if not found:
        print(f"Warning: Python executable '{python_exec}' not found in PATH or as given path. Trying anyway.")

    try:
        lcsc_ids = read_lcsc_ids(input_file)
    except ValueError as e:
        print(f"Error: {e}")
        return 2

    if not lcsc_ids:
        print("No LCSC IDs found in input file.")
        return 0

    if not force:
        existing = read_existing_ids(output_dir)
        new_ids = [i for i in lcsc_ids if i not in existing]
        print(f"Skipping {len(lcsc_ids) - len(new_ids)} part(s) already in the library.")
        lcsc_ids = new_ids
        if not lcsc_ids:
            print("✅ Nothing new to add.")
            return 0

    os.makedirs(os.path.dirname(output_dir) or ".", exist_ok=True)

    # hardware/ is the KiCad project folder, which KiCad calls ${KIPRJMOD}
    project_dir = os.path.dirname(os.path.abspath(__file__))
    output_path = os.path.abspath(output_dir)
    in_project = output_path.startswith(project_dir + os.sep)

    failed = []
    for idx, lcsc_id in enumerate(lcsc_ids, start=1):
        cmd = [
            python_exec,
            "-m", "easyeda2kicad",
            "--full",
            f"--lcsc_id={lcsc_id}",
            f"--output={output_path}",
        ]
        if in_project:
            cmd.append("--project-relative")  # portable 3D model paths
        if force:
            cmd.append("--overwrite")
        print(f"[{idx}/{len(lcsc_ids)}] Running: {' '.join(cmd)}")
        try:
            subprocess.run(cmd, check=True, cwd=project_dir)
        except subprocess.CalledProcessError as e:
            print(f"❌ Error processing {lcsc_id}: {e}")
            failed.append(lcsc_id)
        except FileNotFoundError as e:
            print(f"❌ Executable not found: {e}")
            return 3

    if failed:
        print(f"❌ Failed: {', '.join(failed)}")
        return 1

    print("✅ All commands completed.")
    return 0

def main(argv=None):
    parser = argparse.ArgumentParser(description="Run easyeda2kicad for the LCSC IDs in a BOM CSV.")
    parser.add_argument("input_file", nargs="?", default="./lcsc.csv", help="CSV file with an LCSC ID column")
    parser.add_argument("output_dir", nargs="?", default="./lib/lcsc", help="Output directory")
    parser.add_argument("--python", dest="python_exec", default="python",
                        help="Python executable to use (default: 'python')")
    parser.add_argument("--force", action="store_true",
                        help="Re-download every part, overwriting existing ones")
    args = parser.parse_args(argv)

    sys.exit(run_easyeda2kicad_from_file(args.input_file, args.output_dir, args.python_exec, args.force))

if __name__ == "__main__":
    main()
'@

New-File "hardware/run.ps1" @'
Push-Location $PSScriptRoot
try { python lcsc.py @args }
finally { Pop-Location }
'@
