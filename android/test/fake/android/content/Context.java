package android.content;
import java.io.*; public class Context { public static final String JOB_SCHEDULER_SERVICE="j",CONNECTIVITY_SERVICE="c"; public File dir; public ContentResolver r=new ContentResolver(); public boolean online=true; android.app.job.JobScheduler js=new android.app.job.JobScheduler();
 public Context getApplicationContext(){return this;} public File getFilesDir(){return dir;} public File getExternalFilesDir(String s){File f=new File(dir,"ext");f.mkdirs();return f;} public ContentResolver getContentResolver(){return r;}
 public Object getSystemService(String s){ return s.equals("j")?js:new android.net.ConnectivityManager(online); } }
