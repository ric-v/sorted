package app.sorted;
import org.json.*; import java.io.*; import java.nio.file.*;
/** Saving to the shared file with a pretend phone and cloud: made new, cut off, offline, damaged, changed by others, loaded changes. */
public class SyncTest { static int n,bad; static android.content.Context c=new android.content.Context();
 static void ok(String w,boolean b){n++;if(!b){bad++;System.out.println("FAIL "+w);}}
 static String err() throws Exception { return App.ledger(c).d.optString("syncError"); }
 static void sync() throws Exception { final java.util.concurrent.CountDownLatch l=new java.util.concurrent.CountDownLatch(1); App.sync(c,new App.Done(){public void done(boolean k){l.countDown();}}); l.await(); }
 static void pick() throws Exception { App.pickUp(c); sync(); }
 static String cloud(){ return new String(c.r.cloud,App.U); }
 static JSONObject row(String id) throws Exception { JSONArray a=new JSONObject(cloud()).getJSONArray("transactions"); for(int i=0;i<a.length();i++) if(a.getJSONObject(i).getString("id").equals(id)) return a.getJSONObject(i); return null; }
 static void set(final String k,final Object v){ App.change(c,false,new App.Change(){public boolean run(Ledger l) throws JSONException{l.d.put(k,v);return true;}}); }
 static void add(final String payee){ App.change(c,true,new App.Change(){public boolean run(Ledger l) throws JSONException{l.addManual(new JSONObject().put("amount",12.25).put("payee",payee).put("category","Groceries").put("account","Cash"),System.currentTimeMillis());return true;}}); }
 static boolean has(String p){ return cloud().contains("\"payee\":\""+p+"\""); }
 public static void main(String[] a) { try { run(a); } catch (Throwable e) { e.printStackTrace(System.out); System.exit(1); } }
 static void run(String[] a) throws Exception {
  c.dir=Files.createTempDirectory("app").toFile(); String base=new String(Files.readAllBytes(Paths.get(a[0])),App.U);
  Files.write(new File(c.dir,"ledger.json").toPath(),"{\"entries\":[{\"id\":\"old1\",\"at\":1798270000000,\"paise\":5000,\"out\":true,\"payee\":\"from before\",\"account\":\"Cash\",\"ref\":\"\",\"spending\":true,\"category\":\"Groceries\",\"status\":\"ok\",\"text\":\"\",\"note\":\"\",\"src\":[]}],\"file\":\"content://old.csv\"}".getBytes());
  sync(); ok("nothing is written before a file is chosen, not even to the old CSV",c.r.writes==0);
  Files.write(new File(c.getExternalFilesDir(null),"finance.json").toPath(),base.getBytes(App.U)); pick();
  ok("USB file taken in",!new File(c.dir,"ext/finance.json").exists()&&App.history(c).length()>1000&&App.ledger(c).d.optBoolean("full"));
  set("cloud","x"); set("made",true); c.r.readFails=false; sync();
  ok("new file filled "+err(),err().isEmpty()&&has("from before")&&new JSONObject(cloud()).getJSONArray("transactions").length()==new JSONObject(base).getJSONArray("transactions").length()+1&&!App.ledger(c).d.has("made"));
  int w=c.r.writes; sync(); ok("no needless write",c.r.writes==w);
  add("p-one"); c.r.cut=100000; sync(); ok("cut-off save reported",!err().isEmpty()&&c.r.cloud.length==100000);
  sync(); ok("and repaired",err().isEmpty()&&has("p-one"));
  c.online=false; add("p-two"); w=c.r.writes; sync(); ok("offline waits",c.r.writes==w&&err().contains("No connection")); c.online=true; sync(); ok("then saves",has("p-two")&&err().isEmpty());
  byte[] good=c.r.cloud; for(String x:new String[]{"","hello","{\"format\":\"other\"}"}){ c.r.cloud=x.getBytes(); add("p-"+x.length()); w=c.r.writes; sync(); ok("wrong file left alone: "+x,c.r.writes==w&&cloud().equals(x)&&!err().isEmpty()); }
  c.r.cloud=good; sync(); ok("kept meanwhile",has("p-0")&&has("p-5")&&has("p-18")&&err().isEmpty());
  ok("earlier versions kept",App.copies(c).length>=2);
  // Another writer put back an old copy.
  c.r.cloud=base.getBytes(App.U); sync(); ok("phone rows come back",has("from before")&&has("p-one")&&has("p-two"));
  // A changed version arrives over USB while offline; the shared file has it once online.
  JSONObject g=new JSONObject(cloud()); JSONArray t=g.getJSONArray("transactions"); String id=t.getJSONObject(5).getString("id"); long later=System.currentTimeMillis()+5000;
  t.getJSONObject(5).put("category","Health").put("updated_at",Portable.iso(later)); t.put(new JSONObject(t.getJSONObject(5).toString()).put("id","brandnew").put("date","2026-12-25")); g.put("goals",new JSONArray().put("new goal")).put("updated_at",Portable.iso(later));
  c.online=false; Files.write(new File(c.getExternalFilesDir(null),"finance.json").toPath(),g.toString().getBytes(App.U)); pick(); ok("shown at once",App.history(c).contains("brandnew"));
  c.online=true; add("p-late"); sync(); ok("loaded changes reach the shared file",row(id).getString("category").equals("Health")&&row("brandnew")!=null&&cloud().contains("new goal")&&has("p-late")&&!new File(c.dir,"loaded.json").exists());
  Files.write(new File(c.getExternalFilesDir(null),"finance.json").toPath(),"junk".getBytes()); w=c.r.writes; pick(); ok("junk over USB ignored",c.r.writes==w&&new File(c.dir,"ext/finance.json").exists());
  // Payments keep coming in while the file is being saved, and the pages never wait long for the data.
  new File(c.dir,"ext/finance.json").delete(); final long[] worst={0}; final boolean[] stop={false};
  Thread in=new Thread(){public void run(){for(int i=0;i<40;i++){long t0=System.nanoTime();add("busy"+i+"x");worst[0]=Math.max(worst[0],System.nanoTime()-t0);try{Thread.sleep(25);}catch(InterruptedException e){}}stop[0]=true;}}; in.start();
  while(!stop[0]) sync(); in.join(); sync(); int kept=0; for(int i=0;i<40;i++) if(has("busy"+i+"x")&&App.ledger(c).d.toString().contains("busy"+i+"x")) kept++;
  ok("nothing lost while saving: "+kept,kept==40&&err().isEmpty()); System.out.println("longest wait while saving, ms: "+worst[0]/1000000);
  for(int i=0;i<15;i++){ add("many"+i); sync(); } ok("copies limited",App.copies(c).length<=11);
  Files.write(Paths.get(a[1]),c.r.cloud); System.out.println((n-bad)+" of "+n+" sync checks passed"); System.exit(bad); } }
