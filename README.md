# KicadProjectInitalizationScripts

Reads [LCSC IDs]([https://www.lcsc.com/) from a BOM CSV and downloads each part's KiCad symbol, footprint and 3D model using [easyeda2kicad](https://github.com/uPesy/easyeda2kicad.py).

## Requirements

- Windows with PowerShell
- Python on your PATH
- KiCad
- [easyeda2kicad](https://github.com/uPesy/easyeda2kicad.py): `python -m pip install easyeda2kicad`
- An internet connection

## Setup

From the folder containing `init.ps1`:

```powershell
.\init.ps1 my-project
```

If PowerShell blocks the script:

```powershell
powershell -ExecutionPolicy Bypass -File .\init.ps1 my-project
```

Resulting File structure"

```
my-project\
├── hardware\
│   ├── lib\          downloaded libraries
│   ├── lcsc.csv      your parts list
│   ├── lcsc.py       importer
│   └── run.ps1       launcher
└── software\
```

Running `init.ps1` again only creates missing files. It never overwrites existing ones. To update a script, delete it first, then run `init.ps1` again.

## The parts list

Add one part per row to `hardware\lcsc.csv`:

```csv
Name,LCSC ID,Description,Designator,Quantity
MCU,C2040,"RP2040, QFN-56",U1,1
10k resistor,C25804,0603 1%,"R1,R2",2
```

- Only the `LCSC ID` column is read.
- Columns can be in any order, and you can add more.
- IDs are a `C` followed by digits. Find them on the part's LCSC page.
- Put quotes around values that contain commas.
- Blank rows, rows starting with `#`, and duplicate IDs are ignored.
- BOM exports work if the ID column has a recognized name, such as `LCSC`, `LCSC Part #` or `Supplier Part`. Add other names to `ID_HEADERS` in `lcsc.py`, in lowercase with no spaces or punctuation.

If you edit the file in Excel, save it as CSV and close Excel before running.

## Running

```powershell
.\hardware\run.ps1
```

Only parts missing from the symbol library are downloaded, so you can add rows and rerun at any time.

| Task | Command |
|---|---|
| Add new parts | `.\hardware\run.ps1` |
| Re-download everything | `.\hardware\run.ps1 --force` |
| Use a different BOM | `.\hardware\run.ps1 other.csv` |
| Use a different output library | `.\hardware\run.ps1 lcsc.csv lib/power` |
| Use a specific Python | `.\hardware\run.ps1 --python C:\path\to\python.exe` |
| Show help | `.\hardware\run.ps1 --help` |

Paths you pass are relative to the `hardware` folder.

**Warning:** `--force` overwrites manual edits to every part in the CSV. Commit or back up `hardware\lib` first.

To refresh a single part, run this from `hardware`:

```powershell
python -m easyeda2kicad --full --lcsc_id=C2040 --output=./lib/lcsc --overwrite
```

## Adding the libraries to KiCad

Save your KiCad project in `hardware`, then do this once after the first import:

1. **Preferences > Manage Symbol Libraries > Project Specific Libraries:** add `hardware\lib\lcsc.kicad_sym` with the nickname `lcsc`.
2. **Preferences > Manage Footprint Libraries > Project Specific Libraries:** add `hardware\lib\lcsc.pretty` with the nickname `lcsc`.

Keep the nickname `lcsc` so symbols can find their footprints. For a different output library, use its name as the nickname.

## Tips

- **Check every new footprint** against the datasheet before ordering boards. Pay attention to pin 1, pad size and orientation.
- **Commit `lcsc.csv` and `lib\` to Git.** The project then works without downloading again, and you can undo a bad overwrite.
- **Keep your own parts in a separate library** so `--force` can't touch them.

## Troubleshooting

| Problem | Fix |
|---|---|
| `No module named easyeda2kicad` | Install it with the same Python: `python -m pip install easyeda2kicad` |
| `No LCSC ID column found` | Rename the header to `LCSC ID` |
| `Skipping non-LCSC value` | Correct that cell |
| A part fails with "Footprint already exists" | Another part likely uses the same footprint. Check that the symbol's footprint is correct. |
| A part is skipped but its footprint or model is missing | Refresh that single part with the command above |
| 3D model doesn't show in KiCad | In the footprint's properties, under 3D Models, point the path to the file in `${KIPRJMOD}/lib/lcsc.3dshapes/` |
