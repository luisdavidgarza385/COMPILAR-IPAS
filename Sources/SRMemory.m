#import "SRMemory.h"
#include <mach/mach.h>
#include <mach/vm_region.h>
#include <mach/vm_map.h>
#include <mach/mach_vm.h>
#include <mach-o/dyld.h>
#include <dlfcn.h>
#include <string.h>
#include <stdio.h>

bool SRReadMem(uintptr_t addr, void *out, size_t size)
{
    if (addr < 0x1000 || !out || size == 0 || size > (1u << 20)) return false;
    vm_size_t got = 0;
    kern_return_t kr = vm_read_overwrite(mach_task_self(),
                                         (vm_address_t)addr,
                                         (vm_size_t)size,
                                         (vm_address_t)(uintptr_t)out,
                                         &got);
    return (kr == KERN_SUCCESS && got == size);
}

bool SRWriteMem(uintptr_t addr, const void *in, size_t size)
{
    if (addr < 0x1000 || !in || size == 0 || size > (1u << 20)) return false;
    kern_return_t kr = vm_write(mach_task_self(),
                                (vm_address_t)addr,
                                (vm_offset_t)(uintptr_t)in,
                                (mach_msg_type_number_t)size);
    return kr == KERN_SUCCESS;
}

bool SRIsReadable(uintptr_t addr, size_t size)
{
    if (addr < 0x1000) return false;
    vm_address_t region = (vm_address_t)addr;
    vm_size_t regionSize = 0;
    vm_region_basic_info_data_64_t info;
    mach_msg_type_number_t count = VM_REGION_BASIC_INFO_COUNT_64;
    mach_port_t objectName = MACH_PORT_NULL;
    kern_return_t kr = vm_region_64(mach_task_self(), &region, &regionSize,
                                    VM_REGION_BASIC_INFO_64,
                                    (vm_region_info_t)&info, &count, &objectName);
    if (kr != KERN_SUCCESS) return false;
    if (!(info.protection & VM_PROT_READ)) return false;
    return (addr + size) <= (uintptr_t)(region + regionSize);
}

uintptr_t SRImageBase(const char *name)
{
    if (!name) return 0;
    uint32_t count = _dyld_image_count();
    for (uint32_t i = 0; i < count; i++) {
        const char *path = _dyld_get_image_name(i);
        if (!path) continue;
        if (strstr(path, name)) {
            const struct mach_header *h = _dyld_get_image_header(i);
            if (h) return (uintptr_t)h;
        }
    }
    return 0;
}

uintptr_t SRFollowChain(uintptr_t base, const uint64_t *offsets, int count)
{
    uintptr_t cur = base;
    for (int i = 0; i < count; i++) {
        if (!cur) return 0;
        uintptr_t next = 0;
        if (!SRReadMem(cur + offsets[i], &next, sizeof(next))) return 0;
        cur = next;
    }
    return cur;
}

bool SRReadUnityString(uintptr_t addr, char *buf, size_t buflen)
{
    if (!buf || buflen < 2) return false;
    buf[0] = 0;
    int32_t len = 0;
    if (!SRReadMem(addr + 0x10, &len, sizeof(len))) return false;
    if (len <= 0 || len > 48) return false;

    uintptr_t chars = addr + 0x14;
    size_t o = 0;
    for (int32_t i = 0; i < len && o + 4 < buflen; i++) {
        uint16_t c = 0;
        if (!SRReadMem(chars + i * 2, &c, sizeof(c))) break;
        if (c == 0) break;
        if (c < 0x80) {
            buf[o++] = (char)c;
        } else if (c < 0x800) {
            buf[o++] = (char)(0xC0 | (c >> 6));
            buf[o++] = (char)(0x80 | (c & 0x3F));
        } else {
            buf[o++] = (char)(0xE0 | (c >> 12));
            buf[o++] = (char)(0x80 | ((c >> 6) & 0x3F));
            buf[o++] = (char)(0x80 | (c & 0x3F));
        }
    }
    buf[o] = 0;
    return o > 0;
}

uintptr_t SRReadPtr(uintptr_t addr)
{
    uintptr_t v = 0;
    SRReadMem(addr, &v, sizeof(v));
    return v;
}

uint64_t SRReadU64(uintptr_t addr)
{
    uint64_t v = 0;
    SRReadMem(addr, &v, sizeof(v));
    return v;
}

int32_t SRReadInt(uintptr_t addr)
{
    int32_t v = 0;
    SRReadMem(addr, &v, sizeof(v));
    return v;
}

float SRReadFloat(uintptr_t addr)
{
    float v = 0.f;
    SRReadMem(addr, &v, sizeof(v));
    return v;
}

bool SRReadVec3(uintptr_t addr, float out[3])
{
    return SRReadMem(addr, out, sizeof(float) * 3);
}
