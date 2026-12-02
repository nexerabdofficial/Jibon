package com.example.jibon

import android.app.Activity
import android.content.Intent
import android.graphics.Color
import android.os.Bundle
import android.view.Gravity
import android.view.WindowManager
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView

class AlarmActivity : Activity() {
 override fun onCreate(savedInstanceState: Bundle?) {
   super.onCreate(savedInstanceState)
   if (android.os.Build.VERSION.SDK_INT >= 27) { setShowWhenLocked(true); setTurnScreenOn(true) }
   window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON or WindowManager.LayoutParams.FLAG_ALLOW_LOCK_WHILE_SCREEN_ON)
   val root=LinearLayout(this).apply { orientation=LinearLayout.VERTICAL; gravity=Gravity.CENTER; setPadding(48,48,48,48); setBackgroundColor(Color.rgb(15,118,110)) }
   val heading=TextView(this).apply { text="JIBON • সময় হয়েছে"; textSize=28f; setTextColor(Color.WHITE); gravity=Gravity.CENTER }
   val label=TextView(this).apply { text=intent.getStringExtra("title")?:""; textSize=22f; setTextColor(Color.WHITE); gravity=Gravity.CENTER; setPadding(0,28,0,56) }
   val stop=Button(this).apply { text="ALARM বন্ধ করুন"; textSize=20f; setPadding(40,24,40,24); setOnClickListener { dismissAlarm() } }
   root.addView(heading); root.addView(label); root.addView(stop); setContentView(root)
 }
 private fun dismissAlarm(){
   val i=Intent(this,AlarmService::class.java).apply { action="com.example.jibon.DISMISS_ALARM" }
   startService(i); finish()
 }
 override fun onBackPressed(){ dismissAlarm() }
}
