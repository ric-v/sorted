import app.sorted.*;
import org.json.*;
public class T {
  static int bad=0,n=0;
  static void ok(String w,boolean b){n++; if(!b){bad++;System.out.println("FAIL "+w);}}
  static void t(boolean bank,String label,String title,String body,int kind,boolean out,String amt,String payee,String acct,String cat){
    Parser.Result r=Parser.parse(bank,label,title,body);
    String got=r.kind+"|"+r.out+"|"+r.paise/100.0+"|"+r.payee+"|"+r.account+"|"+r.category;
    String want=kind+"|"+out+"|"+(amt.isEmpty()?0.0:Double.parseDouble(amt))+"|"+payee+"|"+acct+"|"+cat;
    if(kind==0) ok(body+" -> "+got,r.kind==0&&r.text.isEmpty()); else ok(body+"\n   got  "+got+"\n   want "+want,got.equals(want));
  }
  public static void main(String[] a) throws Exception{
    String E="Eating out and delivery",S="Shopping";
    t(false,"Messages","AX-KOTAKB-S","Sent Rs.250.00 from Kotak Bank AC X1111 to swiggy@ybl on 26-12-26.UPI Ref 636112345678. Not you, https://kotak.com/KBANKT/Fraud",1,true,"250","swiggy@ybl","Kotak",E);
    t(false,"Messages","AX-KOTAKB-S","Received Rs.500.00 in your Kotak Bank AC X1111 from meera@okaxis on 26-12-26.UPI Ref:636112345679.",1,false,"500","meera@okaxis","Kotak","Money in");
    t(false,"Messages","VM-HDFCBK-S","Sent Rs.30.00\nFrom HDFC Bank A/C *1234\nTo RIVER TEA STALL\nOn 26/12/26\nRef 636112345680\nNot You?\nCall 18002586161/SMS BLOCK UPI to 7308080808",1,true,"30","RIVER TEA STALL","HDFC Bank",E);
    t(false,"Messages","VM-HDFCBK-S","Spent Rs.499 On HDFC Bank Card 1234 At SWIGGY INSTAMART On 2026-12-26:13:22:11.Not You? To Block+Reissue Call 18002586161",1,true,"499","SWIGGY INSTAMART","HDFC card","Groceries");
    t(false,"Messages","JD-ICICIT-S","INR 1,499.00 spent using ICICI Bank Card XX1234 on 26-Dec-26 on AMAZON PAY IN. Avl Limit: INR 1,23,456.00. If not you, call 1800 2662/SMS BLOCK 1234 to 9215676766.",1,true,"1499","AMAZON PAY IN","ICICI card",S);
    t(false,"Messages","JX-IDFCFB-S","Transaction Successful! INR 245.00 spent on your IDFC FIRST Bank Credit Card ending XX1234 at ZOMATO on 26 DEC 2026 at 01:12 PM Avbl Limit: INR 98,000.00",1,true,"245","ZOMATO","IDFC card",E);
    t(false,"Messages","AD-YESBNK-S","INR 500.00 spent on YES BANK Card X1234 @UPI_SHELL INDIA 26-12-2026 01:12:00 pm. Avl Lmt INR 40,000.00",1,true,"500","UPI_SHELL INDIA","Yes Bank card","Fuel and car");
    t(false,"Messages","AD-YESBNK-S","Your A/C XX2222 with YES BANK is debited for INR 9,500.00 on 03-12-2026 towards ABCB LOAN. Avl bal INR 1,20,000.00",1,true,"9500","ABCB LOAN","Yes Bank","");
    t(false,"Messages","AX-KOTAKB-S","123456 is your OTP for Rs.2,000 txn at AMAZON on Kotak Bank card 1234. Do not share",0,true,"","","","");
    t(true,"Kotak811","Kotak811","Use login code 445566 to sign in",0,true,"","","","");
    t(true,"Kotak811","Payment successful","₹120 paid to Rapido from Kotak Bank a/c XX1111",1,true,"120","Rapido","Kotak","Travel and entertainment");
    t(true,"Kotak811","Money received","₹900 credited to your account XX1111 from MEERA K",1,false,"900","MEERA K","Kotak","Money in");
    t(true,"Kotak811","Grab it","Get flat ₹200 off on your first card payment",0,true,"","","","");
    t(true,"Kotak811","Payment failed","Your payment of ₹120 to Rapido failed",0,true,"","","","");
    t(true,"HDFC Bank","Bill due","Your HDFC Bank Credit Card bill of Rs 43,000 is due on 04-01-2027",0,true,"","","","");
    t(true,"Google Pay","Google Pay","You paid ₹80.00 to Varun Tester",1,true,"80","Varun Tester","","");
    t(true,"Google Pay","Google Pay","MEERA paid you ₹80.00",1,false,"80","MEERA","","Money in");
    t(true,"Scapia","Transaction alert","₹1,234 spent at INDIGO on your Scapia Federal credit card ending 1234",1,true,"1234","INDIGO","Scapia card","Travel and entertainment");
    t(false,"Messages","Mum","I paid Rs 500 to the plumber today",0,true,"","","","");
    t(false,"WhatsApp","Group","Kotak is giving Rs 500 cashback",0,true,"","","","");
    t(false,"Messages","AX-KOTAKB-S","Rs.250.00 refund credited to your Kotak Bank AC X1111 from MYNTRA on 26-12-26",1,false,"250","MYNTRA","Kotak","Money in");
    t(false,"Messages","VM-HDFCBK-S","Payment of Rs.12,000.00 has been received towards your HDFC Bank Credit Card ending 1234 on 26-12-26",1,false,"12000","","HDFC card","Card bill");
    t(false,"Gmail","InstaAlerts HDFC Bank","You have done a UPI txn. Rs.65.00 has been debited from account 1234 to VPA q123@ybl CHAI POINT on 26-12-26. Your UPI transaction reference number is 636112345699.",1,true,"65","q123@ybl CHAI POINT","HDFC Bank","");
    t(false,"Messages","JD-ICICIT-S","ICICI Bank Acct XX123 debited for Rs 240.00 on 26-Dec-26; BLUE TOKAI COFFEE credited. UPI:636112345611.",1,true,"240","BLUE TOKAI COFFEE","ICICI Bank",E);
    Parser.Result m=Parser.parse(false,"Messages","AX-KOTAKB-S","Sent Rs.1234567.00 from Kotak Bank AC X1111 to a@ybl. UPI Ref 636112345678. https://x.y/z");
    ok("mask "+m.text, m.text.contains("xx5678")&&!m.text.contains("6361")&&!m.text.contains("https")&&m.text.contains("1234567.00"));

    // With a data file loaded, payments get the account names used there.
    java.util.List<String> known=java.util.Arrays.asList("Kotak","HDFC Bank","HDFC card","ICICI Travel card","Scapia card","Cash");
    for(String[] x:new String[][]{{"from Kotak Bank Card X1","Kotak"},{"on your HDFC Bank Card 1","HDFC card"},{"From HDFC Bank A/C 1","HDFC Bank"},{"your ICICI Bank Acct 1","ICICI Travel card"},{"on your Federal Bank card","Scapia card"},{"from IDFC FIRST Bank","",},{"at a shop",""}})ok("known account "+x[0],Parser.parse(true,"","","Rs 10 paid "+x[0]+" to X Y",known).account.equals(x[1]));
    ok("family with and without a name",Portable.family("Sent to family")&&Portable.family("Sent to Sam and family")&&Portable.family("From family")&&!Portable.family("Family doctor"));

    Ledger l=new Ledger(null); long w=1798270000000L;
    JSONArray es=l.d.getJSONArray("entries");
    Parser.Result sms=Parser.parse(false,"Messages","AX-KOTAKB-S","Sent Rs.80.00 from Kotak Bank AC X1111 to varun@ybl on 26-12-26.UPI Ref 636112345678.");
    Parser.Result g=Parser.parse(true,"Google Pay","Google Pay","You paid ₹80.00 to Varun Tester");
    ok("first",l.add("gpay",g,w)); ok("repost",!l.add("gpay",g,w)); ok("merge",l.add("sms",sms,w+60000)&&es.length()==1);
    ok("merged fields",es.getJSONObject(0).getString("account").equals("Kotak")&&es.getJSONObject(0).getString("ref").equals("636112345678"));
    ok("sms repost",!l.add("sms",sms,w+60000)&&es.length()==1);
    ok("second real payment",l.add("gpay",g,w+5*60000)&&es.length()==2);
    ok("restart",!new Ledger(l.d.toString()).add("gpay",g,w));
    Parser.Result h=Parser.parse(false,"Messages","VM-HDFCBK","Sent Rs.80.00\nFrom HDFC Bank A/C *1234\nTo X Y\nOn 26/12/26\nRef 636112349999");
    ok("other account kept apart",l.add("mail",h,w+61000)&&es.length()==3);
    ok("needs category",Ledger.missing(es.getJSONObject(0)).equals("category"));
    l.edit(es.getJSONObject(0).getString("id"),new JSONObject().put("category","Groceries"),true,w);
    ok("learned for the same payee",es.getJSONObject(1).getString("category").equals("Groceries"));
    l.addManual(new JSONObject().put("amount",19.99).put("payee","tea"),w); ok("manual",es.getJSONObject(3).getLong("paise")==1999);
    JSONObject hf=Portable.history(new JSONObject(new String(java.nio.file.Files.readAllBytes(java.nio.file.Paths.get(a[0])),"UTF-8")));
    Ledger L=new Ledger(null); L.add("sms",Parser.parse(false,"Messages","AX-KOTAKB-S","Sent Rs.80.00 from Kotak Bank AC X1111 to Lakeview Apartments on 26-12-26.UPI Ref 636112345678."),w);
    L.history(hf,w); String lc=L.d.getJSONArray("entries").getJSONObject(0).getString("category"); ok("learned from statements "+lc,!lc.isEmpty());
    portable(a);
    reminder(); parity(a); similar(a);
    System.out.println((n-bad)+" of "+n+" passed"); if(bad>0)System.exit(1);
  }
  static final java.util.TimeZone tz=java.util.TimeZone.getTimeZone("Asia/Kolkata");
  static java.util.Map<String,JSONObject> rows(String s) throws Exception{java.util.Map<String,JSONObject> m=new java.util.LinkedHashMap<>();JSONArray a=new JSONObject(s).getJSONArray("transactions");for(int i=0;i<a.length();i++)m.put(a.getJSONObject(i).getString("id"),a.getJSONObject(i));return m;}
  static void save(String n,String s) throws Exception{java.nio.file.Files.write(java.nio.file.Paths.get("/tmp/tc/"+n),s.getBytes("UTF-8"));}
  static JSONObject hedit(JSONArray s,String cat,String payee,String note) throws Exception{JSONObject x=s.optJSONObject(6);return new JSONObject().put("payee",payee).put("was",s.getString(3)).put("from",s.getString(5)).put("category",cat).put("note",note).put("paise",Math.abs(s.getLong(4))).put("out",s.getLong(4)<0).put("u",x==null?0:x.optLong("u"));}
  /** The whole path with a data file: capture, edit, save, changes made by others, another phone. */
  static void portable(String[] a) throws Exception{
    String base=new String(java.nio.file.Files.readAllBytes(java.nio.file.Paths.get(a[0])),"UTF-8");
    JSONObject f=new JSONObject(base),hi=Portable.history(f); JSONArray rows=hi.getJSONArray("rows"),tx=f.getJSONArray("transactions");
    ok("all rows shown",rows.length()==tx.length());
    long now=Math.max(1798290000000L,java.time.OffsetDateTime.parse(f.getString("updated_at")).toInstant().toEpochMilli()/1000*1000+60000); /* after the file's last change */ Ledger l=new Ledger(null);
    ok("nothing to save when nothing changed",Portable.merge(base,null,l,now,tz)==null);
    JSONArray k=null; for(int i=0;i<rows.length();i++){JSONArray r=rows.getJSONArray(i); if(r.getString(2).equals("Kotak")&&r.getLong(4)<-10000&&r.getString(5).equals("Shopping"))k=r;}
    java.text.SimpleDateFormat p=new java.text.SimpleDateFormat("yyyy-MM-dd HH:mm"); p.setTimeZone(tz);
    long at=p.parse(k.getString(1)+" 09:15").getTime();
    l.add("sms",Parser.parse(false,"Messages","AX-KOTAKB-S","Sent Rs."+(-k.getLong(4)/100.0)+" from Kotak Bank AC X1111 to someone@ybl on 1-1-26."),at);
    l.add("sms",Parser.parse(false,"Messages","AX-KOTAKB-S","Sent Rs.7654321.00 from Kotak Bank AC X1111 to 9876543210@ybl on 26-12-26.UPI Ref 636112345678."),now);
    l.add("gpay",Parser.parse(true,"Google Pay","Google Pay","MEERA paid you \u20b980.00"),now-600000);
    l.add("sms",Parser.parse(false,"Messages","VM-HDFCBK-S","Payment of Rs.12,000.00 has been received towards your HDFC Bank Credit Card ending 1234 on 26-12-26"),now);
    l.addManual(new JSONObject().put("amount",31.5).put("payee","tea").put("category","Eating out and delivery").put("account","Cash"),now);
    l.add("gpay",Parser.parse(true,"Google Pay","Google Pay","You paid \u20b981.00 to Varun Tester"),now); JSONArray es=l.d.getJSONArray("entries");
    l.edit(es.getJSONObject(5).getString("id"),new JSONObject().put("status","ignored"),false,now);
    l.edit(es.getJSONObject(0).getString("id"),new JSONObject().put("category","Health").put("status","ok").put("spending",true),false,now);
    JSONArray s=rows.getJSONArray(rows.length()-1);
    l.edit("h:"+s.getString(0),hedit(s,"Wedding","New name","n1"),true,now);
    JSONObject st=new JSONObject(l.d.toString()).put("dup",new Portable.Index(hi).match(es,tz)).put("full",true).put("allowed",true).put("battery",true).put("now",now).put("cloud","content://x").put("cloudWhere","Google Drive").put("histAt",5);
    save("state.json",st.toString()); save("hist.json",hi.toString());
    String out=Portable.merge(base,null,l,now,tz); save("saved.json",out);
    java.util.Map<String,JSONObject> m=rows(out); JSONObject o=new JSONObject(out),kr=m.get(k.getString(0)),dr=m.get("phone-"+es.getJSONObject(0).getString("id")),sr=m.get(s.getString(0));
    ok("captured payments saved",m.size()==tx.length()+5);
    ok("duplicate marked",dr.getString("duplicate_of").equals(k.getString(0))&&dr.getString("source").equals("phone")&&kr.getString("category").equals("Health")&&kr.getString("original_category").equals("Shopping"));
    ok("statement edit",sr.getString("category").equals("Wedding")&&sr.getString("original_category").equals(s.getString(5))&&sr.getString("payee").equals("New name")&&sr.getString("note").equals("n1"));
    ok("numbers masked",!out.contains("9876543210")&&!out.contains("7654321.00 from"));
    java.util.Iterator<String> it=f.keys(); boolean same=true; while(it.hasNext()){String x=it.next(); if(!java.util.Arrays.asList("transactions","checks","updated_at").contains(x)&&!f.get(x).toString().equals(o.get(x).toString())){same=false;System.out.println("changed "+x);}} ok("other sections unchanged",same);
    ok("a second save changes nothing",Portable.merge(out,null,l,now+5000,tz)==null);

    // Someone else fills in a phone row, corrects a statement row and a section, and adds a statement row.
    String un="phone-"+es.getJSONObject(1).getString("id"); JSONObject g=new JSONObject(out); JSONArray gt=g.getJSONArray("transactions");
    for(int i=0;i<gt.length();i++){JSONObject t=gt.getJSONObject(i); if(t.getString("id").equals(un)){t.put("category","Rent").put("updated_at",Portable.iso(now+60000)); t.remove("status"); t.remove("missing");} if(t.getString("id").equals(s.getString(0)))t.put("category","Groceries").put("updated_at",Portable.iso(now+60000));}
    gt.put(new JSONObject().put("id","new1").put("date","2026-12-26").put("account","Cash").put("payee","tea stall").put("amount",-31.5).put("category","Other day-to-day").put("source","statement"));
    g.put("goals",new JSONArray().put("changed goal")).put("future_section",new JSONObject().put("x",1)).put("updated_at",Portable.iso(now+60000));
    // Meanwhile the phone captures and edits another payment. The other version is loaded, and not in the shared file.
    l.edit(es.getJSONObject(2).getString("id"),new JSONObject().put("note","birthday"),false,now+90000);
    Ledger viaDrive=new Ledger(l.d.toString()),stale=new Ledger(l.d.toString());
    for(int way=0;way<2;way++){ Ledger x=way==0?viaDrive:l; String r=way==0?Portable.merge(g.toString(),null,x,now+120000,tz):Portable.merge(Portable.merge(out,null,x,now+100000,tz),g.toString(),x,now+120000,tz); if(way==1)save("saved2.json",r);
      m=rows(r); JSONObject e1=x.d.getJSONArray("entries").getJSONObject(1),n=new JSONObject(r);
      ok(way+" others' changes kept",m.get(un).getString("category").equals("Rent")&&!m.get(un).has("status")&&m.get(s.getString(0)).getString("category").equals("Groceries")&&n.getJSONArray("goals").getString(0).equals("changed goal")&&n.has("future_section"));
      ok(way+" and reach the phone",e1.getString("category").equals("Rent")&&e1.getString("payee").contains("9876543210"));
      ok(way+" phone change kept",m.get("phone-"+x.d.getJSONArray("entries").getJSONObject(2).getString("id")).getString("note").equals("birthday"));
      ok(way+" new statement row replaces the typed one",m.get("phone-"+x.d.getJSONArray("entries").getJSONObject(4).getString("id")).optString("duplicate_of").equals("new1")&&m.get("new1").getString("category").equals("Eating out and delivery"));
      ok(way+" then nothing more to save",Portable.merge(r,null,x,now+130000,tz)==null);
      if(way==1){ // A writer with an old copy wiped the phone's rows: they come back.
        String back=Portable.merge(base,null,x,now+200000,tz); ok("lost phone rows come back",rows(back).size()==tx.length()+5);
        // An older version is loaded by mistake.
        String old=Portable.merge(r,out,x,now+210000,tz); ok("an old file undoes nothing",old==null);
        JSONArray z=null,hr=Portable.history(new JSONObject(r)).getJSONArray("rows"); for(int i=0;i<hr.length();i++)if(hr.getJSONArray(i).getString(0).equals(s.getString(0)))z=hr.getJSONArray(i);
        x.edit("h:"+s.getString(0),hedit(z,"Health",z.getString(3),""),false,now); // the phone's clock runs behind
        ok("a later phone edit wins",rows(Portable.merge(r,null,x,now+220000,tz)).get(s.getString(0)).getString("category").equals("Health"));
        // Someone removes a wrong duplicate mark.
        JSONObject u=new JSONObject(r); JSONArray ut=u.getJSONArray("transactions"); for(int i=0;i<ut.length();i++)if(ut.getJSONObject(i).optString("duplicate_of").equals("new1")){ut.getJSONObject(i).remove("duplicate_of");ut.getJSONObject(i).put("updated_at",Portable.iso(now+300000));}
        String v=Portable.merge(u.toString(),null,x,now+310000,tz); ok("a removed duplicate mark stays removed",!v.contains("\"duplicate_of\":\"new1\""));
      }
    }
    // Budget limits: a change on the phone is saved, survives a newer file without it, and gives way to a newer change.
    Ledger b1=new Ledger(null); String line=f.getJSONArray("budget").getJSONObject(4).getString("category"); int lines=f.getJSONArray("budget").length();
    b1.limit(new JSONObject().put("category",line).put("limit",12345.5).put("now",1),now); b1.limit(new JSONObject().put("category","Wedding").put("limit",500).put("now",10),now);
    String bs=Portable.merge(base,null,b1,now,tz); JSONArray bb=new JSONObject(bs).getJSONArray("budget"); save("limits.json",bs);
    ok("limit saved",bb.getJSONObject(4).getDouble("limit")==12345.5&&bb.getJSONObject(4).getString("note").equals(f.getJSONArray("budget").getJSONObject(4).getString("note"))&&bb.length()==lines+1&&bb.getJSONObject(lines).getString("category").equals("Wedding"));
    ok("limit saved once",Portable.merge(bs,null,b1,now+9000,tz)==null);
    JSONObject nf=new JSONObject(base).put("updated_at",Portable.iso(now+50000)); nf.getJSONObject("plan").put("starts","2027-02");
    JSONObject nr=new JSONObject(Portable.merge(bs,nf.toString(),b1,now+60000,tz)); ok("limit survives a newer plan",nr.getJSONArray("budget").getJSONObject(4).getDouble("limit")==12345.5&&nr.getJSONObject("plan").getString("starts").equals("2027-02"));
    nf.getJSONArray("budget").getJSONObject(4).put("limit",11000).put("updated_at",Portable.iso(now+70000)); nf.put("updated_at",Portable.iso(now+70000));
    nr=new JSONObject(Portable.merge(bs,nf.toString(),b1,now+80000,tz)); ok("a newer limit wins",nr.getJSONArray("budget").getJSONObject(4).getDouble("limit")==11000);
    ok("pages get the budget",Portable.history(nr).getJSONArray("budget").getJSONObject(4).getLong("u")==(now+70000)/1000*1000);
    Ledger n2=new Ledger(null); ok("another phone",Portable.merge(out,null,n2,now,tz)==null&&n2.d.getJSONArray("entries").length()==5);
    boolean th=false; try{Portable.merge("{\"format\":\"x\"}",null,new Ledger(null),now,tz);}catch(JSONException x){th=true;} ok("unknown file refused",th);
    // An older ledger has no change times.
    JSONObject oldL=new JSONObject(l.d.toString()); for(int i=0;i<oldL.getJSONArray("entries").length();i++){oldL.getJSONArray("entries").getJSONObject(i).remove("ut");oldL.getJSONArray("entries").getJSONObject(i).remove("dup");} oldL.remove("hruleAt"); java.util.Iterator<String> hk=oldL.getJSONObject("hedits").keys(); while(hk.hasNext())oldL.getJSONObject("hedits").getJSONObject(hk.next()).remove("ut");
    ok("older captures carry over",rows(Portable.merge(base,null,new Ledger(oldL.toString()),System.currentTimeMillis(),tz)).size()==tx.length()+5);
  }
  static int in(Ledger l,String from,String body,long when,JSONObject th) throws Exception{return Intake.into(l,"sms",false,"SMS",from,body,when,tz,th);}
  static JSONObject up(JSONArray a,String name) throws Exception{for(int i=0;i<a.length();i++)if(a.getJSONObject(i).getString("name").equals(name))return a.getJSONObject(i);return null;}
  static void bill(String from,String body,String name,String amt,String due) throws Exception{
    Ledger l=new Ledger(null); in(l,from,body,ms("2026-12-26 10:00",tz),null); JSONArray b=l.d.getJSONArray("bills"); String got=b.length()==0?"none":b.getJSONObject(0).getString("name")+"|"+b.getJSONObject(0).getLong("paise")/100.0+"|"+b.getJSONObject(0).getString("due");
    ok(body+"\n   got "+got,name==null?got.equals("none"):got.equals(name+"|"+Double.parseDouble(amt)+"|"+due)); ok("no payment from "+body,l.d.getJSONArray("entries").length()==0);
  }
  /** Bank SMS, bills, balances, budget warnings, tags, splits and own categories. */
  static void parity(String[] a) throws Exception{
    for(String s:new String[]{"AX-KOTAKB-S","VM-HDFCBK","JD-ICICIT-T","JX-IDFCFB-S","AD-YESBNK-S","VK-SCAPIA-S"})ok("bank "+s,Parser.bankSender(s));
    for(String s:new String[]{"+919876543210","9876543210","AX-KOTAKB-P","VM-SWIGGY-S","Mum","KOTAK 9876543210","",null})ok("not opened "+s,!Parser.bankSender(s));
    bill("VM-HDFCBK-S","HDFC Bank Credit Card XX1234 Statement: Total due: Rs.43,000.00 Min due: Rs.2,150.00 Pay by 04-01-2027","HDFC card bill","43000","2027-01-04");
    bill("JD-ICICIT-S","ICICI Bank Credit Card XX1234 Statement is sent to r***@x.com. Total of Rs 5,432.10 or minimum of Rs 280.00 is due by 01-JAN-27.","ICICI card bill","5432.10","2027-01-01");
    bill("JX-IDFCFB-S","Your IDFC FIRST Bank Credit Card ending XX1234 statement dated 22 Dec 2026 is generated. Min Amount Due: INR 620. Total Amount Due: INR 12,345.00. Due Date: 10 Jan 2027","IDFC card bill","12345","2027-01-10");
    bill("AX-KOTAKB-S","Rs.199.00 will be debited from your Kotak Bank AC X1111 on 29-12-26 for NETFLIX mandate.","NETFLIX","199","2026-12-29");
    bill("AX-KOTAKB-S","123456 is your OTP. Rs.199.00 will be debited from your Kotak Bank AC X1111 on 29-12-26 for NETFLIX mandate.",null,"","");
    bill("VM-HDFCBK-S","Payment of Rs 500 on HDFC Bank Card 1234 declined. Total due Rs 900 by 04-01-2027",null,"","");
    bill("VM-HDFCBK-S","Convert your HDFC Bank Credit Card total due of Rs 43,000 into EMI by 04-01-2027. Offer!",null,"","");
    Ledger nb=new Ledger(null); long rn=System.currentTimeMillis(); String nd=new java.text.SimpleDateFormat("dd-MM-yyyy").format(new java.util.Date(rn+10*86400000L)),bt="HDFC Bank Credit Card XX1234 Statement: Total due: Rs.43,000.00 Min due: Rs.2,150.00 Pay by "+nd;
    in(nb,"VM-HDFCBK-S",bt,rn,null); in(nb,"VM-HDFCBK-S",bt,rn+60000,null); ok("a new card bill is told once",nb.fresh.size()==1&&nb.fresh.get(0).getLong("paise")==4300000);
    nb=new Ledger(null); in(nb,"VM-HDFCBK-S",bt,rn-3*86400000L,null); in(nb,"AX-KOTAKB-S","Rs.199.00 will be debited from your Kotak Bank AC X1111 on "+nd+" for NETFLIX mandate.",rn,null); ok("old bills and autopay are not",nb.fresh.isEmpty()&&nb.d.getJSONArray("bills").length()==2);
    long t=ms("2026-12-26 10:00",tz); Ledger l=new Ledger(null); JSONArray es=l.d.getJSONArray("entries");
    String s1="Sent Rs.250.00 from Kotak Bank AC X1111 to swiggy@ybl on 26-12-26.UPI Ref 636112345678. Avl bal Rs.12,345.67";
    ok("sms payment",in(l,"AX-KOTAKB-S",s1,t,null)==Intake.PAYMENT&&es.length()==1&&l.touched.equals(es.getJSONObject(0).getString("id")));
    ok("balance",l.d.getJSONObject("balances").getJSONObject("Kotak").getLong("paise")==1234567); String keep=l.d.toString();
    ok("read again changes nothing",in(l,"AX-KOTAKB-S",s1,t+30000,new JSONObject())==Intake.OTHER&&es.length()==1); l=new Ledger(keep); es=l.d.getJSONArray("entries");
    in(l,"AX-KOTAKB-S","Sent Rs.5.00 from Kotak Bank AC X1111 to a@ybl. UPI Ref 636112345111. Avl bal Rs.9.00",t-3600000,null); ok("an older balance is not taken",l.d.getJSONObject("balances").getJSONObject("Kotak").getLong("paise")==1234567);
    in(l,"JD-ICICIT-S","INR 1,499.00 spent using ICICI Bank Card XX1234 on 26-Dec-26 on AMAZON. Avl Limit: INR 1,23,456.00.",t,null); ok("card limit",l.d.getJSONObject("balances").getJSONObject("ICICI card").getLong("paise")==12345600);
    int n0=es.length(); in(l,"AX-KOTAKB-S","445566 is your OTP for Rs.90 at X on Kotak Bank card. Avl bal Rs.77.00",t+60000,null); ok("code leaves nothing",es.length()==n0&&l.d.getJSONObject("stats").getInt("codes")==1&&!l.d.toString().contains("445566")&&l.d.getJSONObject("balances").getJSONObject("Kotak").getLong("paise")==1234567);
    JSONObject th=new JSONObject().put("Kotak","2026-12-25"); Ledger o=new Ledger(null);
    in(o,"AX-KOTAKB-S","Sent Rs.70.00 from Kotak Bank AC X1111 to x@ybl. UPI Ref 636112345001.",ms("2026-12-25 22:00",tz),th); ok("already on the statement",o.d.getJSONArray("entries").length()==0);
    in(o,"AX-KOTAKB-S","Sent Rs.70.00 from Kotak Bank AC X1111 to x@ybl. UPI Ref 636112345002.",ms("2026-12-26 00:10",tz),th); ok("after the statement",o.d.getJSONArray("entries").length()==1);
    in(o,"AD-YESBNK-S","Your A/C XX2222 with YES BANK is debited for INR 9,000.00 on 26-12-2026 towards ALEX. ",t,null); in(o,"AX-KOTAKB-S","Received Rs.9000.00 in your Kotak Bank AC X1111 from ALEX on 26-12-26.UPI Ref:636112345679.",t+60000,null);
    JSONArray oe=o.d.getJSONArray("entries"); ok("own transfer paired "+oe,oe.length()==3&&oe.getJSONObject(1).getString("category").equals("Own transfer")&&oe.getJSONObject(2).getString("category").equals("Own transfer")&&!oe.getJSONObject(1).getBoolean("spending"));

    String base=new String(java.nio.file.Files.readAllBytes(java.nio.file.Paths.get(a[0])),"UTF-8"); JSONObject hi=Portable.history(new JSONObject(base)); JSONArray hr=hi.getJSONArray("rows"); String today="2026-12-26";
    JSONArray u=Bills.upcoming(new Ledger(null),Rows.all(hi,new Ledger(null),new JSONObject(),tz),today); System.out.println("regular payments found:"); for(int i=0;i<u.length();i++)System.out.println("  "+u.getJSONObject(i).getString("due")+" "+u.getJSONObject(i).getString("name")+" "+u.getJSONObject(i).getLong("paise")/100);
    Ledger b=new Ledger(null); in(b,"VM-HDFCBK-S","HDFC Bank Credit Card XX1234 Statement: Total due: Rs.43,000.00 Min due: Rs.2,150.00 Pay by 04-01-2027",t,null);
    Bills.mine(b,new JSONObject().put("name","Gym").put("amount",1500).put("due","2026-10-31").put("monthly",true),t); Bills.mine(b,new JSONObject().put("name","Once").put("amount",10).put("due","2026-12-20"),t);
    java.util.List<Rows.Row> none=new java.util.ArrayList<>(); u=Bills.upcoming(b,none,today); ok("bills listed "+u,u.length()==3&&up(u,"HDFC card bill").getLong("in")==9&&up(u,"Gym").getString("due").equals("2026-12-31")&&up(u,"Once").getLong("in")==-6);
    b.d.getJSONObject("billsPaid").put(up(u,"Gym").getString("key")+"|2026-12-31",true); b.d.getJSONObject("billsPaid").put(up(u,"Once").getString("key")+"|2026-12-20",true); u=Bills.upcoming(b,none,"2026-12-28"); ok("paid ones move on "+u,u.length()==2&&up(u,"Gym").getString("due").equals("2027-01-31"));
    ok("short months",Bills.upcoming(b,none,"2027-02-10").getJSONObject(0).getString("due").equals("2027-01-31")||up(Bills.upcoming(b,none,"2027-02-20"),"Gym").getString("due").equals("2027-02-28"));
    in(b,"VM-HDFCBK-S","Payment of Rs.43,000.00 has been received towards your HDFC Bank Credit Card ending 1234 on 28-12-26",t+2*86400000L,null); u=Bills.upcoming(b,Rows.all(null,b,new JSONObject(),tz),"2026-12-28"); ok("card bill paid "+u,up(u,"HDFC card bill")==null);
    String bs=Portable.merge(base,null,b,t,tz); save("bills.json",bs); JSONArray fb=new JSONObject(bs).getJSONArray("bills"); ok("bills in the file",fb.length()==3); ok("bills saved once",Portable.merge(bs,null,b,t+9000,tz)==null);
    Ledger b2=new Ledger(null); ok("bills reach another phone",Portable.merge(bs,null,b2,t,tz)==null&&b2.d.getJSONArray("myBills").length()==2);
    Bills.mine(b,new JSONObject().put("id",b.d.getJSONArray("myBills").getJSONObject(1).getString("id")).put("gone",true),t+20000); JSONArray g2=new JSONObject(Portable.merge(bs,null,b,t+30000,tz)).getJSONArray("bills"); ok("a deleted bill stays deleted",g2.getJSONObject(1).getString("status").equals("ignored")&&up(Bills.upcoming(b,none,today),"Once")==null);

    // Tags, a split and an own category, on a statement row and on a captured one.
    Ledger p=new Ledger(null); JSONArray s=null; for(int i=0;i<hr.length();i++)if(hr.getJSONArray(i).getString(5).equals("Eating out and delivery")&&hr.getJSONArray(i).getString(1).startsWith("2026-12")&&hr.getJSONArray(i).getLong(4)<-20000)s=hr.getJSONArray(i);
    JSONArray w=new JSONArray().put(new JSONObject().put("name","Anu").put("amount",100).put("settled",false));
    p.edit("h:"+s.getString(0),hedit(s,"Pets",s.getString(3),"").put("tags","Beach trip, Food").put("split",w),false,t); p.d.getJSONArray("cats").put("Pets").put("Hobby");
    p.addManual(new JSONObject().put("amount",300).put("payee","taxi").put("category","Pets").put("account","Cash").put("tags","Beach trip").put("split",w).put("at",t),t);
    java.util.List<Rows.Row> ar=Rows.all(hi,p,new JSONObject(),tz); JSONArray bu=Rows.budget(hi,p,ar,"2026-12"); JSONObject st=new JSONObject(p.d.toString()).put("dup",new JSONObject()).put("full",true).put("allowed",true).put("battery",true).put("now",t).put("cloud","x").put("cloudWhere","Google Drive").put("histAt",5).put("smsOn",true).put("smsAllowed",true).put("notify",true);
    st.put("upcoming",up(b.d.getJSONArray("bills"),"HDFC card bill")==null?new JSONArray():Bills.upcoming(b2,Rows.all(hi,b2,new JSONObject(),tz),today)).put("balances",l.d.getJSONObject("balances")).put("myBills",b2.d.getJSONArray("myBills")); save("parity.json",new JSONObject().put("state",st).put("budget",bu).toString()); save("parity-hist.json",hi.toString());
    String ps=Portable.merge(base,null,p,t,tz); save("tags.json",ps); JSONObject pr=rows(ps).get(s.getString(0)); ok("tags and split saved",pr.getJSONArray("tags").length()==2&&pr.getJSONArray("split").getJSONObject(0).getDouble("amount")==100&&pr.getString("category").equals("Pets")); ok("saved once",Portable.merge(ps,null,p,t+9000,tz)==null);
    JSONObject h2=Portable.history(new JSONObject(ps)); ok("own categories come back",h2.getJSONArray("cats").toString().contains("Hobby")); Ledger p2=new Ledger(null); Portable.merge(ps,null,p2,t,tz); JSONObject pe=p2.d.getJSONArray("entries").getJSONObject(0); ok("tags and split reach another phone",pe.getString("tags").equals("Beach trip")&&pe.getJSONArray("split").length()==1);
    ok("same totals from the file",Rows.budget(h2,p2,Rows.all(h2,p2,new JSONObject(),tz),"2026-12").toString().equals(bu.toString()));
    p.edit("h:"+s.getString(0),hedit(s,"Pets",s.getString(3),"").put("tags","").put("split",new JSONArray()),false,t+60000); pr=rows(Portable.merge(ps,null,p,t+70000,tz)).get(s.getString(0)); ok("tags and split removed",!pr.has("tags")&&!pr.has("split"));
    JSONArray bw=new JSONArray().put(new JSONObject().put("name","Shopping").put("title","Shopping").put("limit",10000).put("spent",8500)).put(new JSONObject().put("name","Rent").put("title","Rent and home costs").put("limit",10000).put("spent",9000));
    java.util.List<String> wl=Rows.warnings(bw,p,"2027-01"); ok("80% "+wl,wl.size()==1&&wl.get(0).equals("Shopping: \u20b915 left of \u20b9100")); ok("told once",Rows.warnings(bw,p,"2027-01").isEmpty()); bw.getJSONObject(0).put("spent",12000); ok("over",Rows.warnings(bw,p,"2027-01").get(0).contains("over")); ok("new month",Rows.warnings(bw,p,"2027-02").size()==1);
    in(p,"AX-KOTAKB-S","Rs 500 debited from Kotak Bank AC X1111 at atm. Avl bal Rs.100.50",t,null); JSONObject ac=null; JSONArray al=new JSONObject(Portable.merge(ps,null,p,t+80000,tz)).getJSONArray("accounts"); ac=up(al,"Kotak"); ok("balance in the file "+ac,ac.getDouble("balance")==100.5&&ac.has("balance_as_of"));
  }
  static Rows.Row at(JSONObject hi,Ledger l,JSONObject d,String id) throws Exception{for(Rows.Row r:Rows.all(hi,l,d,tz))if(r.id.equals(id))return r;return null;}
  static JSONArray hrow(String id,String p,String cat) throws Exception{return new JSONArray().put(id).put("2026-03-0"+(1+id.length()%9)).put("Kotak").put(p).put(-10000).put(cat);}
  /** Tagging one payment also tags the uncategorised ones like it. */
  static void similar(String[] a) throws Exception{ planning(new String(java.nio.file.Files.readAllBytes(java.nio.file.Paths.get(a[0])),"UTF-8"));
    String LO="Other day-to-day"; long t=ms("2026-12-26 10:00",tz); JSONObject none=new JSONObject();
    JSONArray rs=new JSONArray(); String[][] R={{"a","Silver Birch Hi",LO},{"b","SILVER BIRCH HILLS PLANTATIONS",LO},{"c","Silver Birch Hi","Shopping"},{"d","Swiggy Instamart",LO},{"e","Swiggy",LO},{"f","UPI payment",LO},{"g","UPI payment",LO},{"h","Silver Birch Hi",LO},{"i","Mohan Das",LO},{"j","Mohan Das Pillai",LO},{"k","Silver Birch Hi","Own transfer"}};
    for(String[] r:R)rs.put(hrow(r[0],r[1],r[2])); rs.getJSONArray(1).put(new JSONObject().put("n","keep me").put("g","Trip")); JSONObject hi=new JSONObject().put("rows",rs).put("cats",new JSONArray()).put("budget",new JSONArray());
    Ledger l=new Ledger(null); l.sorted("h:h",t); Parser.Result r=Parser.parse(false,"SMS","AX-KOTAKB-S","Sent Rs.70.00 from Kotak Bank AC X1111 to Silver Birch Hills on 26-12-26.UPI Ref 636112345001."); l.add("sms",r,t); String cap=l.touched;
    l.edit(cap,new JSONObject().put("category","Groceries"),true,t); int n=Similar.apply(hi,l,none,cap,t,tz);
    ok("lookalikes tagged "+n,n==2&&at(hi,l,none,"a").category.equals("Groceries")&&at(hi,l,none,"b").category.equals("Groceries"));
    ok("sorted and tagged ones left alone",at(hi,l,none,"c").category.equals("Shopping")&&at(hi,l,none,"h").category.equals(LO)&&at(hi,l,none,"k").category.equals("Own transfer")); JSONObject he=l.d.getJSONObject("hedits").getJSONObject("h:b"); ok("note and tags kept",he.getString("note").equals("keep me")&&he.getString("tags").equals("Trip"));
    ok("future ones follow",l.guess("Silver Birch Hills Pl","").equals("Groceries")&&l.guess("Silver","").isEmpty());
    Similar.undo(hi,l,none,t+5000,tz); ok("undo",at(hi,l,none,"a").category.equals(LO)&&at(hi,l,none,"b").category.equals(LO)&&!l.d.has("auto")&&at(hi,l,none,cap).category.equals("Groceries")&&l.guess("Silver Birch Hills Pl","").isEmpty()&&l.guess("Silver Birch Hills","").equals("Groceries"));
    for(String[] x:new String[][]{{"e","Eating out and delivery"},{"f","Health"},{"i","Health"},{"a","Wedding"}}){JSONArray z=null;for(int i=0;i<rs.length();i++)if(rs.getJSONArray(i).getString(0).equals(x[0]))z=rs.getJSONArray(i); l.edit("h:"+x[0],hedit(z,x[1],z.getString(3),""),false,t+9000); ok("no others for "+z.getString(3)+" as "+x[1],Similar.apply(hi,l,none,"h:"+x[0],t+9000,tz)==0);}
    // The sample file: a payee tagged once, then saved and undone.
    String base=new String(java.nio.file.Files.readAllBytes(java.nio.file.Paths.get(a[0])),"UTF-8"); hi=Portable.history(new JSONObject(base)); rs=hi.getJSONArray("rows"); JSONArray z=null; int same=0; java.util.Map<String,java.util.Set<String>> g=new java.util.TreeMap<>(); java.util.Set<String> names=new java.util.TreeSet<>();
    for(int i=0;i<rs.length();i++){JSONArray q=rs.getJSONArray(i); if(!q.getString(5).equals(LO)||q.getLong(4)>=0)continue; names.add(q.getString(3)); if(q.getString(3).equals("Kadalmanal")){z=q;same++;}}
    for(String x:names)for(String y:names)if(x.compareTo(y)<0&&Similar.like(Similar.name(x),Similar.name(y)))g.computeIfAbsent(x,k->new java.util.TreeSet<>()).add(y); System.out.println("different spellings joined: "+g);
    long now=java.time.OffsetDateTime.parse(new JSONObject(base).getString("updated_at")).toInstant().toEpochMilli()+60000; Ledger b=new Ledger(null); b.edit("h:"+z.getString(0),hedit(z,"Eating out and delivery",z.getString(3),""),false,now); long t0=System.nanoTime(); n=Similar.apply(hi,b,none,"h:"+z.getString(0),now,tz); System.out.println("took ms "+(System.nanoTime()-t0)/1000000); ok("sample payee "+n+" of "+same,n==same-1);
    String s1=Portable.merge(base,null,b,now,tz); save("similar.json",s1); ok("saved",rows(s1).values().stream().filter(o->o.optString("payee").equals("Kadalmanal")&&o.optString("category").equals("Eating out and delivery")).count()==same);
    JSONObject h1=Portable.history(new JSONObject(s1)); Similar.undo(h1,b,none,now+60000,tz); String s2=Portable.merge(s1,null,b,now+70000,tz); ok("undo reaches the file",rows(s2).values().stream().filter(o->o.optString("payee").equals("Kadalmanal")&&o.optString("category").equals(LO)).count()==same-1);
  }
  /** Choices from the planning pages, a monthly update file, and the morning notes. */
  static void planning(String base) throws Exception{
    JSONObject f=new JSONObject(base); long now=java.time.OffsetDateTime.parse(f.getString("updated_at")).toInstant().toEpochMilli()+60000; Ledger l=new Ledger(null);
    l.pref("extraLoan",new JSONObject("{\"value\":15000}"),now); l.pref("pay:2027-01:emi",new JSONObject("{\"value\":{\"amount\":9500}}"),now); in(l,"AX-KOTAKB-S","Rs 500 debited from Kotak Bank AC X1111 at atm. Avl bal Rs.100.50",now,null);
    String s1=Portable.merge(base,null,l,now,tz); save("plan.json",s1); JSONArray st=new JSONObject(s1).getJSONArray("settings"); ok("choices saved",st.length()==2);
    Ledger two=new Ledger(null); Portable.merge(s1,null,two,now+1000,tz); ok("choices read on a new phone",two.d.getJSONObject("prefs").getJSONObject("extraLoan").getInt("value")==15000);
    l.pref("extraLoan",new JSONObject("{\"value\":null}"),now+5000); String s2=Portable.merge(s1,null,l,now+5000,tz); ok("cleared choice",up2(new JSONObject(s2).getJSONArray("settings"),"extraLoan").isNull("value"));
    JSONObject up=new JSONObject(base).put("updated_at",java.time.Instant.ofEpochMilli(now+90000).toString().substring(0,19)+"+00:00"); up.put("credit_scores",new JSONArray().put(new JSONObject().put("date","2027-01-20").put("score",790).put("source","CIBIL"))); up.remove("settings");
    int had=new JSONObject(s2).getJSONArray("transactions").length(); JSONObject s3=new JSONObject(Portable.merge(s2,up.toString(),l,now+100000,tz));
    ok("update adds its sections",s3.getJSONArray("credit_scores").getJSONObject(0).getInt("score")==790); ok("update keeps choices",s3.getJSONArray("settings").length()==2); ok("update keeps the phone's rows",s3.getJSONArray("transactions").length()==had&&had==f.getJSONArray("transactions").length()+1);
    ok("later balance wins",up(s3.getJSONArray("accounts"),"Kotak").getDouble("balance")==100.5);
    JSONObject h=Portable.history(s3); ok("pages get every section",h.getJSONObject("more").has("trading_months")&&h.getJSONObject("more").has("other_assets")&&!h.getJSONObject("more").has("transactions")&&h.getJSONObject("more").has("card_bills"));
    java.util.List<Rows.Row> none=new java.util.ArrayList<>(); ok("not before January",Rows.waiting(h,none,"2026-12")==null); String w=Rows.waiting(h,none,"2027-01"); ok("waiting "+w,w!=null&&w.contains("8,000")&&w.contains("Sam"));
    Rows.week(Rows.all(h,l,new JSONObject(),tz),"2026-12-14"); long wk=Rows.week(Rows.all(h,l,new JSONObject(),tz),"2026-12-14"); System.out.println("week of 14 Dec: "+wk); java.nio.file.Files.write(java.nio.file.Paths.get("/tmp/tc/week.txt"),(""+wk).getBytes());
    ok("late statements are seen",!Rows.covered(h,new JSONArray(),Rows.all(h,l,new JSONObject(),tz),"2026-12-14",tz)&&Rows.covered(h,new JSONArray(),Rows.all(h,l,new JSONObject(),tz),"2026-08-03",tz));
    Ledger p=new Ledger(null); p.history(h,now); System.out.println("salary learnt: "+p.d.getJSONObject("salary")); in(p,"JX-IDFCFB-S","INR 1,20,000.00 credited to your IDFC FIRST Bank Ac X2222 on 31-12-26. Avl Bal INR 1,40,000.00",now,null); in(p,"JX-IDFCFB-S","INR 5,000.00 credited to your IDFC FIRST Bank Ac X2222 on 31-12-26. Avl Bal INR 1,45,000.00",now+1,null);
    JSONArray pe=p.d.getJSONArray("entries"); ok("salary known, small credit not "+pe,pe.length()==2&&pe.toString().split("\"category\":\"Salary\"").length==2);
  }
  static JSONObject up2(JSONArray a,String id) throws Exception{for(int i=0;i<a.length();i++)if(a.getJSONObject(i).getString("id").equals(id))return a.getJSONObject(i);return null;}
  static long ms(String s,java.util.TimeZone z) throws Exception{java.text.SimpleDateFormat p=new java.text.SimpleDateFormat("yyyy-MM-dd HH:mm");p.setTimeZone(z);return p.parse(s).getTime();}
  static void reminder() throws Exception{
    ok("later today",Ledger.next(ms("2026-12-26 21:59",tz),22,0,tz)==ms("2026-12-26 22:00",tz)); ok("just rung, so tomorrow",Ledger.next(ms("2026-12-26 22:00",tz),22,0,tz)==ms("2026-12-27 22:00",tz));
    ok("over new year",Ledger.next(ms("2026-12-31 23:00",tz),22,0,tz)==ms("2027-01-01 22:00",tz));
    java.util.TimeZone ny=java.util.TimeZone.getTimeZone("America/New_York"); ok("clock change",Ledger.next(ms("2027-03-13 22:30",ny),22,0,ny)==ms("2027-03-14 22:00",ny));
    Ledger l=new Ledger(null); ok("10 pm to start with",l.d.getJSONObject("remind").getInt("h")==22&&l.d.getJSONObject("remind").getBoolean("on"));
    long n=ms("2026-12-26 22:00",tz); String[][] p={{"10","tea","Groceries","0"},{"20","x shop","Other day-to-day","0"},{"30","y shop","Other day-to-day","0"},{"40","","Groceries","0"},{"50","z","Other day-to-day","1"}};
    for(String[] r:p)l.addManual(new JSONObject().put("amount",Double.parseDouble(r[0])).put("payee",r[1]).put("category",r[2]).put("at",n-3600000-(r[3].equals("1")?86400000L:0)),n);
    long[] d=l.day(n,tz); ok("day "+d[0]+" "+d[1],d[0]==10000&&d[1]==3);
    l.sorted(l.d.getJSONArray("entries").getJSONObject(1).getString("id"),n); ok("kept as day-to-day stays away",l.day(n,tz)[1]==2);
    l.edit(l.d.getJSONArray("entries").getJSONObject(2).getString("id"),new JSONObject().put("category","Other day-to-day"),true,n); ok("payee remembered as day-to-day",l.day(n,tz)[1]==1);
    ok("after midnight it is still that day",l.day(ms("2026-12-27 00:30",tz),tz)[0]==10000); ok("next morning is new",l.day(ms("2026-12-27 09:00",tz),tz)[0]==0);
    l.sorted("later",n+61*86400000L); ok("old marks cleared",l.d.getJSONObject("sorted").length()==1);
  }
}
