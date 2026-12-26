package android.content;
import java.io.*; public class ContentResolver { public byte[] cloud=new byte[0]; public int cut=-1; public boolean readFails; public int writes;
 public InputStream openInputStream(android.net.Uri u) throws FileNotFoundException { if(readFails) throw new FileNotFoundException(); return new ByteArrayInputStream(cloud); }
 public OutputStream openOutputStream(android.net.Uri u,String m) { writes++; return new ByteArrayOutputStream(){ public void close() throws IOException { byte[] b=toByteArray(); if(cut>=0){ cloud=java.util.Arrays.copyOf(b,cut); cut=-1; throw new IOException("cut"); } cloud=b; } }; } }
