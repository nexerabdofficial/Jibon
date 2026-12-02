package com.example.jibon

import android.app.*
import android.content.*
import android.os.Build
import java.util.Calendar

object AlarmScheduler {
    fun schedule(context: Context, id:Int, hour:Int, minute:Int, title:String, voice:String, tone:String, routineId:Int, toneVolume:Float=0.85f, duckVolume:Float=0.20f, voiceVolume:Float=1f) {
        val am=context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val i=Intent(context, AlarmReceiver::class.java).apply {
            putExtra("id",id); putExtra("hour",hour); putExtra("minute",minute)
            putExtra("title",title); putExtra("voice",voice); putExtra("tone",tone); putExtra("routineId",routineId); putExtra("toneVolume",toneVolume); putExtra("duckVolume",duckVolume); putExtra("voiceVolume",voiceVolume)
        }
        val pi=PendingIntent.getBroadcast(context,id,i,PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val c=Calendar.getInstance().apply { set(Calendar.HOUR_OF_DAY,hour); set(Calendar.MINUTE,minute); set(Calendar.SECOND,0); set(Calendar.MILLISECOND,0); if(timeInMillis<=System.currentTimeMillis()) add(Calendar.DAY_OF_YEAR,1) }
        val show=PendingIntent.getActivity(context,id+500000,Intent(context,MainActivity::class.java),PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        if(Build.VERSION.SDK_INT>=21) am.setAlarmClock(AlarmManager.AlarmClockInfo(c.timeInMillis,show),pi)
        else am.setExact(AlarmManager.RTC_WAKEUP,c.timeInMillis,pi)
    }
}
