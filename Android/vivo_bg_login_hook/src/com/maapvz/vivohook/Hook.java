package com.maapvz.vivohook;

import android.content.Context;

import de.robv.android.xposed.IXposedHookLoadPackage;
import de.robv.android.xposed.XC_MethodHook;
import de.robv.android.xposed.XposedBridge;
import de.robv.android.xposed.XposedHelpers;
import de.robv.android.xposed.callbacks.XC_LoadPackage.LoadPackageParam;

/**
 * MaaPVZ vivo 渠道后台模式登录适配（LSPosed / Xposed）。
 *
 * 现象：后台虚拟屏里游戏启动后停在启动图，vivo 的 UnionActivity 很快自己 finish；
 * 前台主屏启动则 vivo 秒登正常。
 *
 * 原因：vivo 联运 SDK 的 Helpers.isForeground() 看的是默认屏最顶层包名。后台模式下
 * 默认屏顶层是 MaaPVZ 而不是游戏，于是返回 false，SDK 走 isBackground=true 的分支，
 * 登录失败。这里只把 com.popcap.pvz2cthdbbg 这个客户端的两个判断结果钉成 true，
 * 让 SDK 走前台正常的秒登路径。
 *
 * 仅适配 vivo 服务安全插件 7.8.9.0（com.vivo.sdkplugin）。混淆名 qp2、o0000oo、OooO
 * 都是该版本里的名字；SDK 更新后如果变化，需要重新对应。
 */
public class Hook implements IXposedHookLoadPackage {
    private static final String TARGET_PACKAGE = "com.vivo.sdkplugin";
    private static final String CLIENT_PACKAGE = "com.popcap.pvz2cthdbbg";

    @Override
    public void handleLoadPackage(final LoadPackageParam lpparam) {
        if (!TARGET_PACKAGE.equals(lpparam.packageName)) return;

        try {
            Class<?> helpers = lpparam.classLoader.loadClass("qp2");

            XposedHelpers.findAndHookMethod(helpers, "o0000oo",
                    Context.class, String.class, new XC_MethodHook() {
                        @Override
                        protected void afterHookedMethod(MethodHookParam param) {
                            if (CLIENT_PACKAGE.equals(param.args[1])) {
                                param.setResult(Boolean.TRUE);
                            }
                        }
                    });

            XposedHelpers.findAndHookMethod(helpers, "OooO",
                    Context.class, String.class, boolean.class, new XC_MethodHook() {
                        @Override
                        protected void afterHookedMethod(MethodHookParam param) {
                            if (CLIENT_PACKAGE.equals(param.args[1])) {
                                param.setResult(Boolean.TRUE);
                            }
                        }
                    });

            XposedBridge.log("MaaPVZ vivo background-login hook installed: " + lpparam.processName);
        } catch (Throwable t) {
            XposedBridge.log("MaaPVZ vivo background-login hook failed: " + t);
        }
    }
}
