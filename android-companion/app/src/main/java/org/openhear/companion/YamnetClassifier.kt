package org.openhear.companion

import android.content.Context
import com.google.mediapipe.tasks.audio.audioclassifier.AudioClassifier
import com.google.mediapipe.tasks.audio.core.RunningMode
import com.google.mediapipe.tasks.components.containers.AudioData
import com.google.mediapipe.tasks.core.BaseOptions

/**
 * On-device YAMNet through the MediaPipe Audio Classifier.
 *
 * The model is assets/yamnet.tflite, the MediaPipe YAMNet bundle (float32,
 * sha256 4d8b4a53...584faf). Its embedded label list, yamnet_label_list.txt,
 * is identical to stream/data/yamnet_class_map.csv, so the labels match the
 * Mac path exactly.
 *
 * Each call classifies one 0.975 second window (15,600 samples at 16 kHz),
 * the same window length as stream/sound_classifier.py (WINDOW_SECONDS).
 */
class YamnetClassifier(context: Context) : AutoCloseable {
    private val classifier: AudioClassifier = AudioClassifier.createFromOptions(
        context,
        AudioClassifier.AudioClassifierOptions.builder()
            .setBaseOptions(BaseOptions.builder().setModelAssetPath(MODEL_ASSET).build())
            .setRunningMode(RunningMode.AUDIO_CLIPS)
            .build(),
    )

    private val format = AudioData.AudioDataFormat.builder()
        .setNumOfChannels(1)
        .setSampleRate(SAMPLE_RATE.toFloat())
        .build()

    /** Returns YAMNet label to score for one window. */
    fun classifyWindow(samples: FloatArray): Map<String, Double> {
        val audio = AudioData.create(format, samples.size)
        audio.load(samples)
        val result = classifier.classify(audio)
        val scores = HashMap<String, Double>()
        for (clip in result.classificationResults()) {
            for (classifications in clip.classifications()) {
                for (category in classifications.categories()) {
                    val label = category.categoryName()
                    val score = category.score().toDouble()
                    val previous = scores[label]
                    // A clip can give more than one window; keep the highest score.
                    if (previous == null || score > previous) scores[label] = score
                }
            }
        }
        return scores
    }

    override fun close() = classifier.close()

    companion object {
        const val MODEL_ASSET = "yamnet.tflite"
        const val SAMPLE_RATE = 16_000
        const val WINDOW_SAMPLES = 15_600
    }
}
