#!/usr/bin/env python3
"""Write sail-riscv's configuration for the RISC-V that ZisK runs.

Starts from the default configuration of the pinned sail-riscvand keeps only
what ZisK's transpiler supports in its default build: RV64I, M, A,
Zba, Zbb, Zbs and Zbkb, Zicsr and Zifencei; machine mode only, and no
interrupts.

Memory is ZisK's map: the input (read-only), the ROM (read-only,
executable) and the RAM (read-write), and no physical memory protection (PMP).

Usage: zisk_profile.py <default_config.json> <out.json>
"""

import json
import re
import sys

# The extensions ZisK runs. B is Zba, Zbb and Zbs.
PROFILE = {'M', 'A', 'B', 'Zbkb', 'Zicsr', 'Zifencei'}

# ZisK's architecture ID.
ARCH_ID_ZISK = 0x0FFFEEEE

def main():
    base, out = sys.argv[1], sys.argv[2]
    config = json.loads(re.sub(r'(?m)^\s*//.*$', '', open(base).read()))

    def disable(entry):
        if isinstance(entry, dict):
            for key, value in entry.items():
                if key == 'supported':
                    entry[key] = False
                else:
                    disable(value)

    # Keep only the extensions supported by ZisK
    for name, ext in config['extensions'].items():
        if name in PROFILE:
            if isinstance(ext, dict) and 'supported' in ext:
                ext['supported'] = True
        else:
            disable(ext)

    # V has a support level rather than a flag.
    config['extensions']['V']['support_level'] = 'Disabled'

    # With neither F, V nor S, mstatus.FS and mstatus.VS are read-only zero.
    config['base']['mstatus']['fs_legal_states'] = 'ExtContext_Off'
    config['base']['mstatus']['vs_legal_states'] = 'ExtContext_Off'

    # The architecture ID is ZisK's ID.
    config['platform']['archid'] = ARCH_ID_ZISK

    # No interrupt sources.
    platform = config['platform']
    for kind in platform['interrupts']['machine'].values():
        kind['supported'] = False
    platform['clint']['supported'] = False
    platform['simple_interrupt_generator']['supported'] = False

    # ZisK's memory map, and nothing else: an access outside it, or against
    # its permissions, is an access fault, a trap, as it is a failure on ZisK.
    # The attributes are the default's main memory's but for the permissions;
    # sail-riscv's main memory must be writable, so the read-only regions are
    # IO memory, which changes nothing else of an access.
    memory = config['memory']
    main = next(r for r in memory['regions'] if r['attributes']['mem_type'] == 'MainMemory')

    # Define memory regions:
    #   - base: the starting address of the region
    #   - size: the size of the region in bytes
    #   - readable: it allows reading data from the region
    #   - writable: it allows storing data to the region
    #   - executable: it allows fetching and executing instructions from the region
    def region(base, size, readable, writable, executable):
        r = json.loads(json.dumps(main))
        r['base']['value'], r['size']['value'] = hex(base), hex(size)
        r['attributes'].update(readable=readable, writable=writable, executable=executable,
                               mem_type='MainMemory' if writable else 'IOMemory')
        return r
    memory['regions'] = [
        region(0x1000_0000, 0x8000_0000, True, False, False),  # input, INPUT_ADDR
        region(0x9000_0000, 0x0800_0000, True, False, True),   # ROM, ROM_ADDR
        region(0xA000_0000, 0x2000_0000, True, True, False),   # RAM, RAM_ADDR
    ]

    # ZisK has no PMP.
    memory['pmp']['count'] = 0
    memory['pmp']['usable_count'] = 0

    with open(out, 'w') as f:
        json.dump(config, f, indent=2)
        f.write('\n')
    print(f'wrote {out}: RV64 {" ".join(sorted(PROFILE))}, M-mode only')

if __name__ == '__main__':
    main()