package app.sorted;

import android.app.job.*;

/** Saves to the shared file, or makes the backup of the week. Android starts it when there is a connection. */
public class SyncJob extends JobService {
    @Override public boolean onStartJob(final JobParameters p) {
        Engine.ask(this, p.getJobId() == 3 ? "backup" : "sync", null, new Engine.Done() { public void done(Object ok) { jobFinished(p, !Boolean.TRUE.equals(ok)); } });
        return true;
    }
    @Override public boolean onStopJob(JobParameters p) { return true; }
}
