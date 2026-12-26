#!/usr/bin/env python3
"""Read the macOS kernel log over USB on a host without a CDC-ACM driver (Android phone, root), through usbfs.

Only reads: nothing is ever sent to the console endpoint, because the kernel takes commands there (reboot, edl).
The single control request says "a terminal is open", which starts the log.

usage (Termux, tablet on the USB cable):
  su -c "LD_LIBRARY_PATH=$PREFIX/lib $PREFIX/bin/python $HOME/maclog.py $HOME/mac.log"
It waits for the tablet, shows the log and saves it. Ctrl-C ends it.
"""
import ctypes, errno, fcntl, glob, os, sys, time

CONTROL, BULK, CLAIM = 0xC0185500, 0xC0185502, 0x8004550F   # linux/usbdevice_fs.h, 64-bit
VID, PID, EP_IN, PACKET = '1209', '0001', 0x81, 512


class Ctrl(ctypes.Structure):
    _fields_ = [('type', ctypes.c_uint8), ('request', ctypes.c_uint8), ('value', ctypes.c_uint16), ('index', ctypes.c_uint16),
                ('length', ctypes.c_uint16), ('timeout', ctypes.c_uint32), ('data', ctypes.c_void_p)]


class Bulk(ctypes.Structure):
    _fields_ = [('ep', ctypes.c_uint), ('length', ctypes.c_uint), ('timeout', ctypes.c_uint), ('data', ctypes.c_void_p)]


def text(path):
    try:
        with open(path) as f: return f.read().strip()
    except OSError: return ''


def find():
    for d in glob.glob('/sys/bus/usb/devices/*'):
        if text(d + '/idVendor') == VID and text(d + '/idProduct') == PID:
            return f"/dev/bus/usb/{int(text(d + '/busnum')):03d}/{int(text(d + '/devnum')):03d}"


def session(node, out, ioctl=fcntl.ioctl):
    fd, total = os.open(node, os.O_RDWR), 0
    try:
        for i in (0, 1): ioctl(fd, CLAIM, ctypes.c_uint(i))
        ioctl(fd, CONTROL, Ctrl(0x21, 0x22, 1, 0, 0, 1000, None))   # SET_CONTROL_LINE_STATE, DTR
        buf = ctypes.create_string_buffer(PACKET)
        while True:
            try: n = ioctl(fd, BULK, Bulk(EP_IN, PACKET, 3000, ctypes.addressof(buf)))
            except OSError as e:
                if e.errno == errno.ETIMEDOUT: continue
                raise
            data = bytes(b for b in buf.raw[:n] if b in (9, 10) or 32 <= b < 127)
            total += len(data)
            out.write(data); out.flush()
            sys.stdout.write(data.decode()); sys.stdout.flush()
    except OSError as e:
        print(f'\n--- USB ended after {total} characters: {e.strerror} ---', flush=True)
    finally:
        os.close(fd)


def main():
    if len(sys.argv) != 2: sys.exit(__doc__)
    print('waiting for the tablet (Ctrl-C ends)...', flush=True)
    with open(sys.argv[1], 'ab') as out:
        os.chmod(sys.argv[1], 0o644)
        try:
            while True:
                node = find()
                if node:
                    print('--- connected ---', flush=True)
                    session(node, out)
                time.sleep(0.5)
        except KeyboardInterrupt:
            print('\nsaved in', sys.argv[1])


if __name__ == '__main__':
    main()
