package android.util;
import java.io.*; public class AtomicFile { File f; public AtomicFile(File f){this.f=f;} public File getBaseFile(){return f;} public void delete(){f.delete();} public byte[] readFully() throws IOException {return java.nio.file.Files.readAllBytes(f.toPath());}
 public FileOutputStream startWrite() throws IOException {return new FileOutputStream(f);} public void finishWrite(FileOutputStream o){try{o.close();}catch(IOException e){}} public void failWrite(FileOutputStream o){} }
