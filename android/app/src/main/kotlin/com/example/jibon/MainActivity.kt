package com.example.jibon

import android.content.Intent
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
 private val channel="jibon/alarm"
 override fun onCreate(savedInstanceState:Bundle?){ super.onCreate(savedInstanceState); window.addFlags(WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON) }
 override fun configureFlutterEngine(engine:FlutterEngine){ super.configureFlutterEngine(engine); MethodChannel(engine.dartExecutor.binaryMessenger,channel).setMethodCallHandler { call,result ->
   when(call.method){
    "scheduleDaily"->{ val a=call.arguments as Map<*,*>; AlarmScheduler.schedule(this,(a["id"] as Number).toInt(),(a["hour"] as Number).toInt(),(a["minute"] as Number).toInt(),a["title"] as String,a["voice"] as String,a["tone"] as String,(a["routineId"] as Number).toInt(), (a["toneVolume"] as Number).toFloat(), (a["duckVolume"] as Number).toFloat(), (a["voiceVolume"] as Number).toFloat()); result.success(true) }
    "stopAlarm"->{ stopService(Intent(this,AlarmService::class.java)); result.success(true) }
    else->result.notImplemented()
   }
 } }
}
