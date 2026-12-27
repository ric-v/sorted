# ML Kit (reads scanned statements) finds these classes by name and makes them
# with an empty constructor. Without this rule the finished build cannot read pictures.
-keep class * implements com.google.firebase.components.ComponentRegistrar { <init>(); }
