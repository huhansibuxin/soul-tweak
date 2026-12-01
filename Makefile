# SoulSlim — SOUL 精简插件 (rootless / ElleKit / TrollFools)
# 编译方式照搬已验证的 chatswipe / wctweak：
# - SDK 用 theos/sdks 的 iPhoneOS16.5.sdk
# - 链接仓库内自带 CydiaSubstrate.framework（TrollFools + ElleKit 只加载链接 substrate 的 dylib）

export TARGET = iphone:clang:latest:16.0
export ARCHS = arm64 arm64e
export THEOS_PACKAGE_SCHEME = rootless
export ERROR_ON_WARNINGS = 0
export LOGOS_DEFAULT_GENERATOR = internal

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = SoulSlim

# 日志变体：0=剥离日志（正式版）  1=默认开日志（诊断版）
# CI 用法：make package LOG_DEFAULT=1 / make package LOG_DEFAULT=0
LOG_DEFAULT ?= 0

SoulSlim_FILES = Tweak.xm
SoulSlim_FRAMEWORKS = UIKit
SoulSlim_LDFLAGS = -Wl,-no_warn_inits -F$(THEOS_PROJECT_DIR)/Frameworks -framework CydiaSubstrate
SoulSlim_CFLAGS = -fobjc-arc -fno-modules -w
# ⚠️ Tweak.xm 经 logos 预处理后生成的是 .mm，实际编译走 OBJCFLAGS 规则，
#    只写 _CFLAGS 的话 -D 根本不进 clang 命令（v1.38.0 实测两个包字节完全相同）。
#    三处都带上，确保宏一定送达。
SoulSlim_OBJCFLAGS  = -DSS_LOG_DEFAULT=$(LOG_DEFAULT)
SoulSlim_OBJCCFLAGS = -DSS_LOG_DEFAULT=$(LOG_DEFAULT)
SoulSlim_CFLAGS += -DSS_LOG_DEFAULT=$(LOG_DEFAULT)

include $(THEOS_MAKE_PATH)/tweak.mk
