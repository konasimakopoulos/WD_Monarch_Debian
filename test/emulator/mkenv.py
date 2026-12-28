# environment as the 32-bit stock U-Boot leaves it at 0x10000000: crc32 + data, 8 KiB
import struct,zlib,sys
env=dict(a.split('=',1) for a in sys.argv[2:])
d=b''.join(f'{k}={v}'.encode()+b'\0' for k,v in env.items()).ljust(8188,b'\0')
open(sys.argv[1],'wb').write(struct.pack('<I',zlib.crc32(d))+d)
