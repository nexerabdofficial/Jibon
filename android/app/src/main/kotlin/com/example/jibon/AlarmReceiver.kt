package com.example.jibon
import android.content.*
import android.os.Build

class AlarmReceiver: BroadcastReceiver(){
 override fun onReceive(context:Context,intent:Intent){
   val id=intent.getIntExtra("id",0); val hour=intent.getIntExtra("hour",0); val minute=intent.getIntExtra("minute",0)
   val title=intent.getStringExtra("title")?:"JIBON"; val voice=intent.getStringExtra("voice")?:""; val tone=intent.getStringExtra("tone")?:"classic"; val rid=intent.getIntExtra("routineId",-1)
   AlarmScheduler.schedule(context,id,hour,minute,title,voice,tone,rid,intent.getFloatExtra("toneVolume",0.85f),intent.getFloatExtra("duckVolume",0.20f),intent.getFloatExtra("voiceVolume",1f))
   val s=Intent(context,AlarmService::class.java).apply { putExtras(intent.extras ?: android.os.Bundle()) }
   if(Build.VERSION.SDK_INT>=26) context.startForegroundService(s) else context.startService(s)
 }
}
