package com.example.jibon

import android.app.*
import android.content.*
import android.media.*
import android.os.*
import androidx.core.app.NotificationCompat
import java.io.File

class AlarmService: Service(){
 private var player:MediaPlayer?=null
 private var voicePlayer:MediaPlayer?=null
 private var toneVolume=0.85f; private var duckVolume=0.20f; private var voiceVolume=1f
 private val h=Handler(Looper.getMainLooper())
 private var voice=""; private var tone="classic"; private var title="JIBON"; private var rid=-1
 override fun onBind(i:Intent?)=null
 override fun onStartCommand(i:Intent?,flags:Int,startId:Int):Int{
   if(i?.action=="com.example.jibon.DISMISS_ALARM"){
     h.removeCallbacksAndMessages(null); release(); stopForeground(STOP_FOREGROUND_REMOVE); stopSelf(); return START_NOT_STICKY
   }
   voice=i?.getStringExtra("voice")?:""; tone=i?.getStringExtra("tone")?:"classic"; title=i?.getStringExtra("title")?:"JIBON"; rid=i?.getIntExtra("routineId",-1)?:-1
   toneVolume=i?.getFloatExtra("toneVolume",0.85f)?:0.85f; duckVolume=i?.getFloatExtra("duckVolume",0.20f)?:0.20f; voiceVolume=i?.getFloatExtra("voiceVolume",1f)?:1f
   val channel="jibon_alarm_fullscreen"
   if(Build.VERSION.SDK_INT>=26){ val nm=getSystemService(NotificationManager::class.java); nm.createNotificationChannel(NotificationChannel(channel,"JIBON Alarm",NotificationManager.IMPORTANCE_HIGH).apply { setSound(null,null); lockscreenVisibility=Notification.VISIBILITY_PUBLIC }) }
   val alarmScreen=Intent(this,AlarmActivity::class.java).apply { this.flags=Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP; putExtra("title",title) }
   val fullPi=PendingIntent.getActivity(this,900000+(rid.coerceAtLeast(0)),alarmScreen,PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
   val dismiss=Intent(this,AlarmService::class.java).apply { action="com.example.jibon.DISMISS_ALARM" }
   val dismissPi=PendingIntent.getService(this,910000+(rid.coerceAtLeast(0)),dismiss,PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
   val n=NotificationCompat.Builder(this,channel).setSmallIcon(applicationInfo.icon).setContentTitle("JIBON • সময় হয়েছে").setContentText(title).setCategory(NotificationCompat.CATEGORY_ALARM).setPriority(NotificationCompat.PRIORITY_MAX).setOngoing(true).setAutoCancel(false).setFullScreenIntent(fullPi,true).setContentIntent(fullPi).addAction(android.R.drawable.ic_menu_close_clear_cancel,"বন্ধ করুন",dismissPi).build()
   startForeground(44001,n)
   try { startActivity(alarmScreen) } catch(_:Exception){}
   startToneThenVoice()
   return START_NOT_STICKY
 }
 private fun rawId():Int { val n=when(tone){"digital"->"alarm_digital";"bell"->"alarm_bell";"gentle"->"alarm_gentle";else->"alarm_classic"}; return resources.getIdentifier(n,"raw",packageName) }
 private fun release(){
   try{player?.stop()}catch(_:Exception){}; player?.release(); player=null
   try{voicePlayer?.stop()}catch(_:Exception){}; voicePlayer?.release(); voicePlayer=null
 }
 private fun playTone(){
   try{player?.stop()}catch(_:Exception){}; player?.release(); player=null
   try {
     val media = if(File(tone).isFile) MediaPlayer().apply { setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM).setContentType(AudioAttributes.CONTENT_TYPE_MUSIC).build()); setDataSource(tone); prepare() }
                 else MediaPlayer.create(this,rawId())
     player=media?.apply {
       isLooping=true
       setVolume(toneVolume.coerceIn(0f,1f),toneVolume.coerceIn(0f,1f))
       start()
     }
   }catch(_:Exception){}
 }
 private fun startToneThenVoice(){
   h.removeCallbacksAndMessages(null); release(); playTone()
   if(voice.isNotBlank() && File(voice).exists()) h.postDelayed({playVoice()},3000)
 }
 private fun playVoice(){
   if(voice.isBlank() || !File(voice).exists()) return
   try {
     player?.setVolume(duckVolume.coerceIn(0f,1f),duckVolume.coerceIn(0f,1f))
     voicePlayer?.release()
     voicePlayer=MediaPlayer().apply {
       setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM).setContentType(AudioAttributes.CONTENT_TYPE_SPEECH).build())
       setDataSource(voice)
       setVolume(voiceVolume.coerceIn(0f,1f),voiceVolume.coerceIn(0f,1f))
       setOnCompletionListener {
         it.release(); voicePlayer=null
         player?.setVolume(toneVolume.coerceIn(0f,1f),toneVolume.coerceIn(0f,1f))
         h.postDelayed({playVoice()},6000)
       }
       prepare(); start()
     }
   }catch(_:Exception){
     voicePlayer?.release(); voicePlayer=null
     player?.setVolume(toneVolume.coerceIn(0f,1f),toneVolume.coerceIn(0f,1f))
   }
 }
 override fun onDestroy(){ h.removeCallbacksAndMessages(null); release(); super.onDestroy() }
}
