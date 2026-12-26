package android.app.job;
public class JobScheduler { public java.util.List<JobInfo> l=new java.util.ArrayList<>(); public int schedule(JobInfo j){l.add(j);return 1;} public java.util.List<JobInfo> getAllPendingJobs(){return l;} }
