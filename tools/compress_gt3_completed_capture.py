"""Lossless in-place NTFS compression of a named completed telemetry capture."""
import argparse,ctypes,hashlib,json,shutil,subprocess,time
from pathlib import Path
p=argparse.ArgumentParser(description=__doc__);p.add_argument('capture',type=Path);p.add_argument('--output',type=Path,required=True);a=p.parse_args()
user=Path.home()/'AppData/Local/BeamNG/BeamNG.drive/current';path=a.capture.resolve()
assert path.parent==user.resolve() and path.name.startswith('gt3_fulltelemetry_') and path.suffix=='.jsonl'
def digest():
    h=hashlib.sha256()
    with path.open('rb') as f:
        for block in iter(lambda:f.read(8*1024**2),b''):h.update(block)
    return h.hexdigest()
kernel=ctypes.WinDLL('kernel32',use_last_error=True)
kernel.GetCompressedFileSizeW.argtypes=[ctypes.c_wchar_p,ctypes.POINTER(ctypes.c_ulong)]
kernel.GetCompressedFileSizeW.restype=ctypes.c_ulong
def physical():
    high=ctypes.c_ulong();ctypes.set_last_error(0)
    low=kernel.GetCompressedFileSizeW(str(path),ctypes.byref(high))
    if low==0xffffffff and ctypes.get_last_error():raise ctypes.WinError(ctypes.get_last_error())
    return (high.value<<32)|low
before=path.stat();before_hash=digest()
assert path.stat().st_size==before.st_size and path.stat().st_mtime_ns==before.st_mtime_ns,'Capture is changing; do not compress an active log'
result=dict(path=str(path),logicalBytes=before.st_size,physicalBytesBefore=physical(),freeBytesBefore=shutil.disk_usage(user).free,sha256Before=before_hash,operation='NTFS in-place lossless compression; no file deletion or relocation')
a.output.write_text(json.dumps(result,indent=2)+'\n')
process=subprocess.run(['compact.exe','/C','/I','/Q',str(path)],capture_output=True,text=True)
result.update(exitCode=process.returncode,compactOutput=process.stdout.strip(),compactError=process.stderr.strip(),physicalBytesAfter=physical(),freeBytesAfterImmediate=shutil.disk_usage(user).free)
a.output.write_text(json.dumps(result,indent=2)+'\n')
try:result['sha256After']=digest()
except OSError as error:result['verificationError']=str(error)
result['verifiedIdentical']=result['sha256Before']==result.get('sha256After') and path.stat().st_size==before.st_size
a.output.write_text(json.dumps(result,indent=2)+'\n')
print(json.dumps(result,indent=2),flush=True)
assert result['verifiedIdentical'],'Compression hash mismatch; preserve file and audit for investigation'
assert process.returncode==0,'Compression reported an error; original data hash was checked and retained'
