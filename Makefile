# Zaka TikTok Mod — build bằng Theos
#
# Dùng library.mk (ra .dylib thuần), KHÔNG dùng tweak.mk:
#   → dylib không cần substrate/ellekit, inject bằng TrollFools hay bơm vào IPA
#     bằng Sideloadly đều chạy, không phụ thuộc máy có jailbreak hay không.

ARCHS = arm64
TARGET = iphone:clang:latest:14.0

include $(THEOS)/makefiles/common.mk

LIBRARY_NAME = ZakaTikTokMod

ZakaTikTokMod_FILES = ZKTweak.m ZKModConfig.m ZKSettingsPanel.m
ZakaTikTokMod_CFLAGS = -fobjc-arc -Wno-deprecated-declarations -Wno-unused-variable -O2
ZakaTikTokMod_FRAMEWORKS = UIKit Foundation
ZakaTikTokMod_INSTALL_PATH = /usr/lib

include $(THEOS_MAKE_PATH)/library.mk
