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

SoulSlim_FILES = Tweak.xm
SoulSlim_FRAMEWORKS = UIKit
SoulSlim_LDFLAGS = -Wl,-no_warn_inits -F$(THEOS_PROJECT_DIR)/Frameworks -framework CydiaSubstrate
SoulSlim_CFLAGS = -fobjc-arc -fno-modules -w

include $(THEOS_MAKE_PATH)/tweak.mk
