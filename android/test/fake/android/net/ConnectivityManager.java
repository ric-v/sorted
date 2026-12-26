package android.net;
public class ConnectivityManager { boolean o; public ConnectivityManager(boolean o){this.o=o;} public NetworkInfo getActiveNetworkInfo(){return o?new NetworkInfo():null;} }
