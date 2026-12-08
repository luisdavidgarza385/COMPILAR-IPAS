//
//  SRMemory.h
//  Sensi Reyes
//
//  Lectura/escritura de memoria del proceso del juego.
//  El dylib vive dentro del proceso del juego, asi que no hace falta
//  task_for_pid: leemos con mach_vm_read_overwrite sobre mach_task_self().
//  Eso evita CUALQUIER crash por direccion invalida (devuelve false).
//

#import <Foundation/Foundation.h>
#include <stdint.h>
#include <stdbool.h>

#ifdef __cplusplus
extern "C" {
#endif

/// Copia `size` bytes desde `addr` a `out`. Devuelve false si la direccion no es legible.
bool SRReadMem(uintptr_t addr, void *out, size_t size);

/// Copia `size` bytes desde `in` a `addr`. Devuelve false si la direccion no es escribible.
bool SRWriteMem(uintptr_t addr, const void *in, size_t size);

/// Direccion base de la imagen (macho) cuyo nombre contiene `name`.
/// Ej: SRImageBase("UnityFramework"). Devuelve 0 si no existe.
uintptr_t SRImageBase(const char *name);

/// Resuelve una cadena de punteros: base -> +off[0] -> leer -> +off[1] -> leer ...
/// Devuelve 0 si algun eslabon falla.
uintptr_t SRFollowChain(uintptr_t base, const uint64_t *offsets, int count);

/// Lee un string de Unity (System.String: len int32 en +0x10, chars UTF-16 en +0x14).
/// Rellena buf con UTF-8. Devuelve false si no se pudo.
bool SRReadUnityString(uintptr_t addr, char *buf, size_t buflen);

// Atajos con comprobacion.
uintptr_t SRReadPtr(uintptr_t addr);
uint64_t  SRReadU64(uintptr_t addr);
int32_t   SRReadInt(uintptr_t addr);
float     SRReadFloat(uintptr_t addr);
bool      SRReadVec3(uintptr_t addr, float out[3]);

/// Comprueba rapido si un rango es legible (sin copiar).
bool SRIsReadable(uintptr_t addr, size_t size);

#ifdef __cplusplus
}
#endif
