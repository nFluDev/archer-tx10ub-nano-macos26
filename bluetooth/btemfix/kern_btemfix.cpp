// BTEventMaskFix: makes the Realtek RTL8851BU (TP-Link Archer TX10UB Nano) usable with macOS 26 bluetoothd.
// A Lilu plugin that patches bytes of /usr/sbin/bluetoothd (x86_64) when its pages are validated; nothing on disk changes.
// Tested only with macOS 26.7.3 (25G342). Run scripts/check-bluetoothd.py after every macOS update: every pattern below
// must still match exactly once, otherwise do not load this kext. Boot-arg -btemfixoff disables it.
//
//  1. Set Event Mask Page 2 is not offered by the controller; bluetoothd then abandons initialisation. Continue instead.
//  2. The same code path had already switched the expected completion event of Set Connection Encryption and
//     LE Enable Encryption to Encryption Change v2 (0x59). Without page 2 the controller sends v1 (0x08); keep 0x08.
//  3. bluetoothd uses a random own address it never gives the controller, so LE Set Scan Enable fails (0x12). Its
//     local-address getter now returns the dongle's public address (needs the address at build time).
//  4. Initial LE event mask 0x1f lacks Data Length Change and PHY Update Complete, so LE links wait for PHY forever.
//  5. LE scan reset steps and the "scan stopped" status are tolerated (older workaround, harmless when 3 works).
//  6. Optional (see docs/HOW-IT-WORKS.md): keep the interval a LE peripheral asks for, and the 7.5 ms mouse mode.
#include <Headers/plugin_start.hpp>
#include "bdaddr.h"   // generated: BD_ADDR_0..BD_ADDR_5 (the dongle's own public Bluetooth address)
#include <Headers/kern_api.hpp>

static const uint8_t kFind[] = {
	0x48,0x8d,0x35,0xc1,0x19,0x00,0x00, 0x48,0x8d,0x15,0xdf,0x6a,0x9b,0x00, 0xbf,0x7e,0x00,0x00,0x00, 0x31,0xc0,
	0xe8,0x1d,0x21,0x00,0x00, 0x85,0xc0, 0x74,0x4f, 0x89,0xc3, 0xbf,0x02,0x00,0x00,0x00, 0xbe,0x2e };
static const uint8_t kRepl[] = {
	0x48,0x8d,0x35,0xc1,0x19,0x00,0x00, 0x48,0x8d,0x15,0xdf,0x6a,0x9b,0x00, 0xbf,0x7e,0x00,0x00,0x00, 0x31,0xc0,
	0xe8,0x1d,0x21,0x00,0x00, 0x85,0xc0, 0x74,0x4f, 0x31,0xff, 0xe8,0xa3,0x19,0x00,0x00, 0xeb,0x46 };
static_assert(sizeof(kRepl) == sizeof(kFind), "same length");

// With Page 2 unavailable the controller sends Encryption Change v1 (0x08), but bluetoothd has already switched
// the expected event of Set Connection Encryption and LE Enable Encryption to v2 (0x59). Keep 0x08.
static const uint8_t kEncFind[] = { 0x48, 0x8d, 0x05, 0x5d, 0xa1, 0x9a, 0x00, 0xb1, 0x59, 0x88, 0x88, 0x94, 0x01, 0x00, 0x00, 0x88, 0x88, 0x6c, 0x11, 0x00, 0x00 };
static const uint8_t kEncRepl[] = { 0x48, 0x8d, 0x05, 0x5d, 0xa1, 0x9a, 0x00, 0xb1, 0x08, 0x88, 0x88, 0x94, 0x01, 0x00, 0x00, 0x88, 0x88, 0x6c, 0x11, 0x00, 0x00 };

// bluetoothd uses a random own address that it never gives the controller, so LE Set Scan Enable fails (0x12).
// Its "current local address" getter now returns the public address of this dongle (type 0). The address is given at
// build time (bdaddr.h, written by build-btemfix.sh from the controller or from --bd-addr).
static const uint8_t kAddrFind[] = { 0x55, 0x48, 0x89, 0xe5, 0x0f, 0xb6, 0x05, 0x66, 0xbe, 0x91, 0x00, 0x48, 0x8d, 0x0c, 0xc5, 0x00, 0x00, 0x00, 0x00, 0x48, 0x29, 0xc1 };
static const uint8_t kAddrRepl[] = { 0x55, 0x48, 0x89, 0xe5, 0xc6, 0x07, 0x00, 0xc7, 0x47, 0x01, BD_ADDR_0, BD_ADDR_1, BD_ADDR_2, BD_ADDR_3, 0x66, 0xc7, 0x47, 0x05, BD_ADDR_4, BD_ADDR_5, 0x5d, 0xc3 };
static_assert(sizeof(kAddrFind) == sizeof(kAddrRepl), "same length");

// Initial LE event mask 0x1f lacks Data Length Change and PHY Update Complete, so an LE link waits for PHY
// forever (LE_READY_WAIT_FOR_PHY). Add those two bits (6 and 11).
static const uint8_t kLeMaskFind[] = { 0x1f, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x7f, 0xfa, 0x86, 0x3f, 0xff, 0xf3, 0x0b, 0x00 };
static const uint8_t kLeMaskRepl[] = { 0x5f, 0x08, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x7f, 0xfa, 0x86, 0x3f, 0xff, 0xf3, 0x0b, 0x00 };

// Honour the LE peripheral's requested connection interval: do not raise the minimum to 15 ms (jbe -> jmp) and
// do not widen min..max to 15 ms apart (je -> jmp). Lets an LE mouse run at its 7.5 ms instead of 15-26 ms.
static const uint8_t kConnScaleFind[] = { 0xf3, 0x0f, 0x10, 0x1d, 0x1b, 0x5d, 0x39, 0x00, 0x0f, 0x2e, 0xda, 0x76, 0x77, 0x48, 0x8d, 0x05, 0xaf, 0xcf, 0x46 };
static const uint8_t kConnScaleRepl[] = { 0xf3, 0x0f, 0x10, 0x1d, 0x1b, 0x5d, 0x39, 0x00, 0x0f, 0x2e, 0xda, 0xeb, 0x77, 0x48, 0x8d, 0x05, 0xaf, 0xcf, 0x46 };
static const uint8_t kConnGapFind[] = { 0xa8, 0x01, 0xf3, 0x0f, 0x11, 0x65, 0xac, 0x74, 0x7b, 0x0f, 0x28, 0xc2, 0xf3, 0x0f, 0x5c };
static const uint8_t kConnGapRepl[] = { 0xa8, 0x01, 0xf3, 0x0f, 0x11, 0x65, 0xac, 0xeb, 0x7b, 0x0f, 0x28, 0xc2, 0xf3, 0x0f, 0x5c };

// bluetoothd has a mode that keeps third-party LE mice at 7.5 ms, switched off unless "the platform supports it".
// Drop that check (je -> nop nop).
static const uint8_t kLowLatFind[] = { 0xff, 0x48, 0x8b, 0x08, 0x48, 0x89, 0xc7, 0xff, 0x91, 0x40, 0x01, 0x00, 0x00, 0x84, 0xc0, 0x74, 0x5f, 0x48, 0x8d, 0x3d, 0x30, 0x3f, 0x46, 0x00, 0x48 };
static const uint8_t kLowLatRepl[] = { 0xff, 0x48, 0x8b, 0x08, 0x48, 0x89, 0xc7, 0xff, 0x91, 0x40, 0x01, 0x00, 0x00, 0x84, 0xc0, 0x90, 0x90, 0x48, 0x8d, 0x3d, 0x30, 0x3f, 0x46, 0x00, 0x48 };

// LE scan reset: the RTL8851BU answers steps 1 and 3 with "invalid parameters" (718); continue (je -> jmp).
static const uint8_t kScanLoc3Find[] = { 0x85, 0xff, 0x74, 0x0a, 0xbe, 0x03, 0x00, 0x00, 0x00, 0xe9, 0x3e, 0x00, 0x00, 0x00, 0x80, 0x3d, 0x3c, 0x32, 0x91, 0x00, 0x01 };
static const uint8_t kScanLoc3Repl[] = { 0x85, 0xff, 0xeb, 0x0a, 0xbe, 0x03, 0x00, 0x00, 0x00, 0xe9, 0x3e, 0x00, 0x00, 0x00, 0x80, 0x3d, 0x3c, 0x32, 0x91, 0x00, 0x01 };
static const uint8_t kScanLoc1Find[] = { 0x85, 0xff, 0x74, 0x0a, 0xbe, 0x01, 0x00, 0x00, 0x00, 0xe9, 0x3a, 0xff, 0xff, 0xff, 0x80, 0x3d, 0x33, 0x31, 0x91, 0x00, 0x01, 0x75, 0x09, 0x80, 0x3d, 0x30, 0x31, 0x91, 0x00, 0x00 };
static const uint8_t kScanLoc1Repl[] = { 0x85, 0xff, 0xeb, 0x0a, 0xbe, 0x01, 0x00, 0x00, 0x00, 0xe9, 0x3a, 0xff, 0xff, 0xff, 0x80, 0x3d, 0x33, 0x31, 0x91, 0x00, 0x01, 0x75, 0x09, 0x80, 0x3d, 0x30, 0x31, 0x91, 0x00, 0x00 };

// Scan stopped with 718 (invalid parameters): take the recovery path bluetoothd has for 712 (cmp 0x2c8 -> 0x2ce).
static const uint8_t kStopFind[] = { 0x41, 0x81, 0xfe, 0xc8, 0x02, 0x00, 0x00, 0x0f, 0x85, 0xdb, 0x03, 0x00, 0x00, 0x4c, 0x8b, 0x33, 0x4c, 0x89, 0xf7 };
static const uint8_t kStopRepl[] = { 0x41, 0x81, 0xfe, 0xce, 0x02, 0x00, 0x00, 0x0f, 0x85, 0xdb, 0x03, 0x00, 0x00, 0x4c, 0x8b, 0x33, 0x4c, 0x89, 0xf7 };

static mach_vm_address_t orgValidate {};

static void patchedValidate(vnode_t vp, memory_object_t pager, memory_object_offset_t off, const void *data,
			    int *validated, int *tainted, int *nx) {
	FunctionCast(patchedValidate, orgValidate)(vp, pager, off, data, validated, tainted, nx);
	char path[PATH_MAX];
	int len = PATH_MAX;
	if (vn_getpath(vp, path, &len) == 0 && UNLIKELY(strcmp(path, "/usr/sbin/bluetoothd") == 0)) {
		if (KernelPatcher::findAndReplace(const_cast<void *>(data), PAGE_SIZE, kFind, sizeof(kFind), kRepl, sizeof(kRepl)))
			SYSLOG("btemfix", "patched event mask");
		if (KernelPatcher::findAndReplace(const_cast<void *>(data), PAGE_SIZE, kEncFind, sizeof(kEncFind), kEncRepl, sizeof(kEncRepl)))
			SYSLOG("btemfix", "patched encryption event");
		#ifndef BTEMFIX_NO_ADDR
		if (KernelPatcher::findAndReplace(const_cast<void *>(data), PAGE_SIZE, kAddrFind, sizeof(kAddrFind), kAddrRepl, sizeof(kAddrRepl)))
			SYSLOG("btemfix", "patched local address");
#endif
		if (KernelPatcher::findAndReplace(const_cast<void *>(data), PAGE_SIZE, kLeMaskFind, sizeof(kLeMaskFind), kLeMaskRepl, sizeof(kLeMaskRepl)))
			SYSLOG("btemfix", "patched LE event mask");
		if (KernelPatcher::findAndReplace(const_cast<void *>(data), PAGE_SIZE, kConnScaleFind, sizeof(kConnScaleFind), kConnScaleRepl, sizeof(kConnScaleRepl)))
			SYSLOG("btemfix", "patched connection scale");
		if (KernelPatcher::findAndReplace(const_cast<void *>(data), PAGE_SIZE, kConnGapFind, sizeof(kConnGapFind), kConnGapRepl, sizeof(kConnGapRepl)))
			SYSLOG("btemfix", "patched connection gap");
		if (KernelPatcher::findAndReplace(const_cast<void *>(data), PAGE_SIZE, kLowLatFind, sizeof(kLowLatFind), kLowLatRepl, sizeof(kLowLatRepl)))
			SYSLOG("btemfix", "patched low latency mouse");
		KernelPatcher::findAndReplace(const_cast<void *>(data), PAGE_SIZE, kScanLoc3Find, sizeof(kScanLoc3Find), kScanLoc3Repl, sizeof(kScanLoc3Repl));
		KernelPatcher::findAndReplace(const_cast<void *>(data), PAGE_SIZE, kScanLoc1Find, sizeof(kScanLoc1Find), kScanLoc1Repl, sizeof(kScanLoc1Repl));
		KernelPatcher::findAndReplace(const_cast<void *>(data), PAGE_SIZE, kStopFind, sizeof(kStopFind), kStopRepl, sizeof(kStopRepl));
	}
}

static void pluginStart() {
	lilu.onPatcherLoadForce([](void *, KernelPatcher &patcher) {
		KernelPatcher::RouteRequest req("_cs_validate_page", patchedValidate, orgValidate);
		if (!patcher.routeMultipleLong(KernelPatcher::KernelID, &req, 1))
			SYSLOG("btemfix", "failed to route cs_validate_page");
	});
}

static const char *bootargOff[] = { "-btemfixoff" };
static const char *bootargDebug[] = { "-btemfixdbg" };
static const char *bootargBeta[] = { "-btemfixbeta" };
PluginConfiguration ADDPR(config) = {
	xStringify(PRODUCT_NAME), parseModuleVersion(xStringify(MODULE_VERSION)), LiluAPI::AllowNormal,
	bootargOff, arrsize(bootargOff), bootargDebug, arrsize(bootargDebug), bootargBeta, arrsize(bootargBeta),
	KernelVersion::Tahoe, KernelVersion::Tahoe, pluginStart };
