#ifndef OLD_IOS_ENGINE_BRIDGE_H
#define OLD_IOS_ENGINE_BRIDGE_H

#ifdef __cplusplus
extern "C" {
#endif

/* Adapter ABI owned by this project. Implement it against the exact qemu-ios
   public C interface; do not assume these are upstream QEMU symbols. */
int oldios_bridge_abi_version(void);

#ifdef __cplusplus
}
#endif

#endif
