Push-Location $PSScriptRoot
try { python lcsc.py @args }
finally { Pop-Location }
