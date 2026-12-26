# The ML Kit OCR plugin refers to these optional script readers. Serea only uses
# Latin. To add Hindi, add its dependency and drop the devanagari line.
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
