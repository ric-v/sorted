package app.sorted;

import android.app.job.*;

public class SyncJob extends JobService {
    @Override public boolean onStartJob(final JobParameters p) {
        Sms.catchUp(this);
        App.sync(this, new App.Done() { public void done(boolean ok) { jobFinished(p, !ok); } });
        return true;
    }
    @Override public boolean onStopJob(JobParameters p) { return true; }
}
