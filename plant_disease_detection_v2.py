#!/home/neurrochmat/jupyter_project/env/bin/python
"""
=============================================================================
 Deteksi Penyakit Tanaman - Versi 2 (Target: 90%+ Accuracy)
=============================================================================

Perbaikan dari versi sebelumnya (~86% accuracy):

1. Oversampling kelas minoritas (multiple_diseases: 91 sampel → ~546 sampel)
   agar model tidak bias ke kelas mayoritas.

2. Augmentasi data lebih kuat: rotation 40°, zoom 30%, channel shift,
   fill_mode='reflect' — membantu model belajar fitur yang lebih robust.

3. Classifier head lebih kuat: Dual Pooling (GAP + GMP) menghasilkan
   2560 fitur (2x lipat), plus 2 Dense layer (512 → 128) sebelum output.

4. Learning rate lebih tinggi di Phase 1 (1e-3 vs 3e-4) agar head
   belajar lebih cepat dan lebih baik.

5. Fine-tuning lebih agresif: buka 80 layer terakhir (vs 40 sebelumnya),
   LR fine-tune 5e-5 (vs 1e-5) agar backbone benar-benar menyesuaikan.

6. Label smoothing dinaikkan ke 0.1 (vs 0.05) untuk regularisasi lebih baik.

7. LR schedule lebih gradual: factor=0.5, patience=4-5 (vs factor=0.3,
   patience=3) agar LR tidak turun terlalu cepat.

8. Early stopping patience lebih tinggi (10-15 vs 8-10) agar model
   punya kesempatan lebih untuk improve.

9. Tetap menyimpan kemampuan export TFLite.
"""

import os
import random
import numpy as np
import pandas as pd
import matplotlib
matplotlib.use('Agg')  # Non-interactive backend untuk server/CLI
import matplotlib.pyplot as plt
import seaborn as sns
import tensorflow as tf

from sklearn.model_selection import train_test_split
from sklearn.utils.class_weight import compute_class_weight
from sklearn.metrics import classification_report, confusion_matrix

from tensorflow.keras.preprocessing.image import ImageDataGenerator
from tensorflow.keras.applications import MobileNetV2
from tensorflow.keras.layers import (
    Input,
    Rescaling,
    GlobalAveragePooling2D,
    GlobalMaxPooling2D,
    Dense,
    Dropout,
    BatchNormalization,
    Activation,
    Concatenate,
)
from tensorflow.keras.models import Model
from tensorflow.keras.optimizers import Adam
from tensorflow.keras.losses import CategoricalCrossentropy
from tensorflow.keras.regularizers import l2
from tensorflow.keras.callbacks import (
    EarlyStopping,
    ReduceLROnPlateau,
    ModelCheckpoint,
    CSVLogger,
)


# ============================================================
# Reproducibility
# ============================================================
SEED = 42
random.seed(SEED)
np.random.seed(SEED)
tf.random.set_seed(SEED)


# ============================================================
# KONFIGURASI PATH — sesuaikan dengan lokasi dataset Anda
# ============================================================
DATASET_DIR = "/home/neurrochmat/jupyter_project/plant-disease/plant-pathology-2020-fgvc7/"
CSV_PATH = os.path.join(DATASET_DIR, "train.csv")
IMAGES_DIR = os.path.join(DATASET_DIR, "images")

# Output directory (sama dengan lokasi script)
OUTPUT_DIR = "/home/neurrochmat/jupyter_project/plant-disease/"


# ============================================================
# Parameter utama
# ============================================================
IMG_SIZE = (224, 224)
BATCH_SIZE = 32
EPOCHS_PHASE_1 = 30       # was 25
EPOCHS_FINE_TUNE = 50      # was 30
LABEL_COLS = ['healthy', 'multiple_diseases', 'rust', 'scab']

# Oversampling: berapa kali lipat kelas minority di-duplicate
MINORITY_OVERSAMPLE_FACTOR = 5

# Fine-tuning: berapa layer terakhir yang dibuka
FINE_TUNE_LAYERS = 80      # was 40


print("=" * 60)
print(" Deteksi Penyakit Tanaman — Versi 2")
print("=" * 60)
print(f"TensorFlow version: {tf.__version__}")
print(f"GPU available: {bool(tf.config.list_physical_devices('GPU'))}")
print(f"Image size: {IMG_SIZE}")
print(f"Batch size: {BATCH_SIZE}")
print()


# ============================================================
# 1. Load dataset dan cek file gambar
# ============================================================
print("Loading dataset...")
train_df = pd.read_csv(CSV_PATH)

train_df['filename'] = train_df['image_id'].astype(str) + '.jpg'
train_df['label'] = train_df[LABEL_COLS].idxmax(axis=1)
train_df['label_idx'] = train_df[LABEL_COLS].values.argmax(axis=1)

# Filter file yang benar-benar ada
train_df['file_exists'] = train_df['filename'].apply(
    lambda x: os.path.exists(os.path.join(IMAGES_DIR, x))
)
missing_count = (~train_df['file_exists']).sum()
if missing_count > 0:
    print(f"Warning: {missing_count} gambar tidak ditemukan — dihapus dari dataset.")
    train_df = train_df[train_df['file_exists']].reset_index(drop=True)

print(f"Jumlah data: {len(train_df)}")
print("\nDistribusi kelas:")
print(train_df['label'].value_counts())
print()


# ============================================================
# 2. Stratified train-validation split
# ============================================================
train_data, val_data = train_test_split(
    train_df,
    test_size=0.20,
    random_state=SEED,
    stratify=train_df['label']
)
train_data = train_data.reset_index(drop=True)
val_data = val_data.reset_index(drop=True)

print(f"Train data (sebelum oversampling): {len(train_data)}")
print(f"Validation data: {len(val_data)}")


# ============================================================
# 3. [PERBAIKAN] Oversample kelas minoritas
# ============================================================
print("\n[PERBAIKAN] Oversampling kelas minoritas (multiple_diseases)...")
minority_mask = train_data['label'] == 'multiple_diseases'
minority_samples = train_data[minority_mask]

oversampled_parts = [train_data]
for _ in range(MINORITY_OVERSAMPLE_FACTOR):
    oversampled_parts.append(minority_samples)

train_data_os = pd.concat(oversampled_parts, ignore_index=True)
train_data_os = train_data_os.sample(frac=1, random_state=SEED).reset_index(drop=True)

print(f"Train data (setelah oversampling): {len(train_data_os)}")
print("\nDistribusi train (oversampled):")
print(train_data_os['label'].value_counts())
print(f"\nDistribusi validasi:")
print(val_data['label'].value_counts(normalize=True).round(3))


# ============================================================
# 4. Class weight (dihitung dari data oversampled)
# ============================================================
class_weights_array = compute_class_weight(
    class_weight='balanced',
    classes=np.arange(len(LABEL_COLS)),
    y=train_data_os['label_idx'].values
)
class_weights = {i: float(w) for i, w in enumerate(class_weights_array)}

print("\nClass weights:")
for idx, weight in class_weights.items():
    print(f"  {LABEL_COLS[idx]}: {weight:.3f}")


# ============================================================
# 5. [PERBAIKAN] ImageDataGenerator — augmentasi lebih kuat
# ============================================================
train_datagen = ImageDataGenerator(
    rotation_range=40,              # was 25  → lebih banyak rotasi
    zoom_range=0.30,                # was 0.20 → zoom lebih agresif
    width_shift_range=0.20,         # was 0.15
    height_shift_range=0.20,        # was 0.15
    shear_range=0.15,               # was 0.10
    brightness_range=(0.70, 1.30),  # was (0.80, 1.20) → variasi brightness lebih lebar
    channel_shift_range=25.0,       # NEW → variasi warna per-channel
    horizontal_flip=True,
    vertical_flip=True,
    fill_mode='reflect'             # was 'nearest' → refleksi lebih natural
)

val_datagen = ImageDataGenerator()  # Validasi TANPA augmentasi

print("\nPreparing training generator (oversampled)...")
train_generator = train_datagen.flow_from_dataframe(
    dataframe=train_data_os,
    directory=IMAGES_DIR,
    x_col='filename',
    y_col=LABEL_COLS,
    target_size=IMG_SIZE,
    color_mode='rgb',
    batch_size=BATCH_SIZE,
    class_mode='raw',
    shuffle=True,
    seed=SEED
)

print("\nPreparing validation generator...")
val_generator = val_datagen.flow_from_dataframe(
    dataframe=val_data,
    directory=IMAGES_DIR,
    x_col='filename',
    y_col=LABEL_COLS,
    target_size=IMG_SIZE,
    color_mode='rgb',
    batch_size=BATCH_SIZE,
    class_mode='raw',
    shuffle=False
)


# ============================================================
# 6. [PERBAIKAN] Build model — Dual Pooling + Head lebih kuat
# ============================================================
print("\n" + "=" * 60)
print("Building improved MobileNetV2 model...")
print("=" * 60)

base_model = MobileNetV2(
    weights='imagenet',
    include_top=False,
    input_shape=IMG_SIZE + (3,)
)
base_model.trainable = False

inputs = Input(shape=IMG_SIZE + (3,), name='input_image')

# MobileNetV2 preprocess: x / 127.5 - 1 (range [-1, 1])
x = Rescaling(scale=1./127.5, offset=-1, name='mobilenetv2_preprocessing')(inputs)

# training=False → BatchNormalization di base model tetap stabil
x = base_model(x, training=False)

# [PERBAIKAN] Dual Pooling: GAP + GMP → 2560 fitur (2x lipat dari 1280)
# GlobalMaxPooling menangkap fitur yang paling menonjol
# GlobalAveragePooling menangkap fitur rata-rata
# Kombinasi keduanya memberi model informasi lebih kaya
gap = GlobalAveragePooling2D(name='global_avg_pool')(x)
gmp = GlobalMaxPooling2D(name='global_max_pool')(x)
x = Concatenate(name='dual_pool_concat')([gap, gmp])

# [PERBAIKAN] Head lebih kuat: 2 Dense layers
x = Dense(512, kernel_regularizer=l2(1e-4), name='dense_512')(x)
x = BatchNormalization(name='bn_1')(x)
x = Activation('relu', name='relu_1')(x)
x = Dropout(0.5, name='dropout_1')(x)  # Higher dropout untuk regularisasi

x = Dense(128, kernel_regularizer=l2(1e-4), name='dense_128')(x)
x = BatchNormalization(name='bn_2')(x)
x = Activation('relu', name='relu_2')(x)
x = Dropout(0.3, name='dropout_2')(x)

outputs = Dense(len(LABEL_COLS), activation='softmax', name='predictions')(x)

model = Model(inputs=inputs, outputs=outputs)

# [PERBAIKAN] LR lebih tinggi (1e-3 vs 3e-4), label smoothing lebih tinggi (0.1 vs 0.05)
model.compile(
    optimizer=Adam(learning_rate=1e-3),
    loss=CategoricalCrossentropy(label_smoothing=0.1),
    metrics=[tf.keras.metrics.CategoricalAccuracy(name='accuracy')]
)

model.summary()


# ============================================================
# 7. Phase 1: Train classifier head (base model frozen)
# ============================================================
checkpoint_path = os.path.join(OUTPUT_DIR, "best_model_v2.weights.h5")

callbacks_phase1 = [
    ModelCheckpoint(
        checkpoint_path,
        monitor='val_accuracy',
        mode='max',
        save_best_only=True,
        save_weights_only=True,
        verbose=1
    ),
    EarlyStopping(
        monitor='val_accuracy',
        mode='max',
        patience=10,        # was 8 → lebih sabar
        restore_best_weights=True,
        verbose=1
    ),
    ReduceLROnPlateau(
        monitor='val_loss',
        factor=0.50,         # was 0.30 → penurunan LR lebih gradual
        patience=4,          # was 3
        min_lr=1e-7,
        verbose=1
    ),
    CSVLogger(os.path.join(OUTPUT_DIR, "training_log_phase1_v2.csv"))
]

print("\n" + "=" * 60)
print("Phase 1: Training classifier head...")
print("=" * 60)
history_phase1 = model.fit(
    train_generator,
    epochs=EPOCHS_PHASE_1,
    validation_data=val_generator,
    callbacks=callbacks_phase1,
    class_weight=class_weights,
    verbose=1
)


# ============================================================
# 8. Phase 2: Fine-tuning (unfreeze layer terakhir base model)
# ============================================================
print("\n" + "=" * 60)
print("Phase 2: Fine-tuning MobileNetV2...")
print("=" * 60)

# Load bobot terbaik dari phase 1
if os.path.exists(checkpoint_path):
    model.load_weights(checkpoint_path)
    print("Loaded best weights from Phase 1.")

base_model.trainable = True

# [PERBAIKAN] Buka 80 layer terakhir (vs 40 sebelumnya)
fine_tune_at = max(0, len(base_model.layers) - FINE_TUNE_LAYERS)

for layer in base_model.layers[:fine_tune_at]:
    layer.trainable = False

# BatchNorm sebaiknya tetap frozen ketika fine-tuning dataset kecil
for layer in base_model.layers[fine_tune_at:]:
    if isinstance(layer, tf.keras.layers.BatchNormalization):
        layer.trainable = False

trainable_count = np.sum([layer.trainable for layer in base_model.layers])
print(f"Trainable layers in base_model: {trainable_count}/{len(base_model.layers)}")

# [PERBAIKAN] Fine-tune LR lebih tinggi (5e-5 vs 1e-5)
model.compile(
    optimizer=Adam(learning_rate=5e-5),
    loss=CategoricalCrossentropy(label_smoothing=0.1),
    metrics=[tf.keras.metrics.CategoricalAccuracy(name='accuracy')]
)

callbacks_finetune = [
    ModelCheckpoint(
        checkpoint_path,
        monitor='val_accuracy',
        mode='max',
        save_best_only=True,
        save_weights_only=True,
        verbose=1
    ),
    EarlyStopping(
        monitor='val_accuracy',
        mode='max',
        patience=15,         # was 10 → lebih sabar
        restore_best_weights=True,
        verbose=1
    ),
    ReduceLROnPlateau(
        monitor='val_loss',
        factor=0.50,         # was 0.30
        patience=5,          # was 3
        min_lr=1e-8,
        verbose=1
    ),
    CSVLogger(os.path.join(OUTPUT_DIR, "training_log_finetune_v2.csv"))
]

print("Starting fine-tuning...")
history_fine = model.fit(
    train_generator,
    epochs=EPOCHS_FINE_TUNE,
    validation_data=val_generator,
    callbacks=callbacks_finetune,
    class_weight=class_weights,
    verbose=1
)


# ============================================================
# 9. Evaluasi akhir
# ============================================================
print("\n" + "=" * 60)
print("Evaluasi Akhir")
print("=" * 60)

if os.path.exists(checkpoint_path):
    model.load_weights(checkpoint_path)
    print("Loaded best validation weights.")

print("\nEvaluating model...")
val_loss, val_accuracy = model.evaluate(val_generator, verbose=1)
print(f"\n{'='*40}")
print(f"  Final Validation Loss:     {val_loss:.4f}")
print(f"  Final Validation Accuracy: {val_accuracy * 100:.2f}%")
print(f"{'='*40}")

# Classification report
print("\n=== Classification Report ===")
val_generator.reset()
y_pred = model.predict(val_generator, verbose=1)
y_pred_classes = np.argmax(y_pred, axis=1)
y_true = np.argmax(val_data[LABEL_COLS].values, axis=1)

print(classification_report(
    y_true, y_pred_classes,
    target_names=LABEL_COLS,
    digits=4
))

# Confusion matrix
cm = confusion_matrix(y_true, y_pred_classes)
print("Confusion Matrix:")
print(cm)


# ============================================================
# 10. Plot training curves
# ============================================================
print("\nSaving training curves...")

fig, axes = plt.subplots(2, 2, figsize=(16, 12))
fig.suptitle('Training Curves — Plant Disease Detection V2', fontsize=16, fontweight='bold')

# Phase 1 accuracy
ax1 = axes[0, 0]
if 'accuracy' in history_phase1.history:
    ax1.plot(history_phase1.history['accuracy'], label='Train Accuracy', color='#2196F3')
    ax1.plot(history_phase1.history['val_accuracy'], label='Val Accuracy', color='#FF5722')
ax1.set_title('Phase 1 — Accuracy')
ax1.set_xlabel('Epoch')
ax1.set_ylabel('Accuracy')
ax1.legend()
ax1.grid(True, alpha=0.3)

# Phase 1 loss
ax2 = axes[0, 1]
if 'loss' in history_phase1.history:
    ax2.plot(history_phase1.history['loss'], label='Train Loss', color='#2196F3')
    ax2.plot(history_phase1.history['val_loss'], label='Val Loss', color='#FF5722')
ax2.set_title('Phase 1 — Loss')
ax2.set_xlabel('Epoch')
ax2.set_ylabel('Loss')
ax2.legend()
ax2.grid(True, alpha=0.3)

# Phase 2 accuracy
ax3 = axes[1, 0]
if 'accuracy' in history_fine.history:
    ax3.plot(history_fine.history['accuracy'], label='Train Accuracy', color='#4CAF50')
    ax3.plot(history_fine.history['val_accuracy'], label='Val Accuracy', color='#FF9800')
ax3.set_title('Phase 2 (Fine-tune) — Accuracy')
ax3.set_xlabel('Epoch')
ax3.set_ylabel('Accuracy')
ax3.legend()
ax3.grid(True, alpha=0.3)

# Phase 2 loss
ax4 = axes[1, 1]
if 'loss' in history_fine.history:
    ax4.plot(history_fine.history['loss'], label='Train Loss', color='#4CAF50')
    ax4.plot(history_fine.history['val_loss'], label='Val Loss', color='#FF9800')
ax4.set_title('Phase 2 (Fine-tune) — Loss')
ax4.set_xlabel('Epoch')
ax4.set_ylabel('Loss')
ax4.legend()
ax4.grid(True, alpha=0.3)

plt.tight_layout()
curves_path = os.path.join(OUTPUT_DIR, "training_curves_v2.png")
plt.savefig(curves_path, dpi=150, bbox_inches='tight')
plt.close()
print(f"Training curves saved to: {curves_path}")

# Confusion matrix heatmap
fig2, ax5 = plt.subplots(figsize=(8, 6))
sns.heatmap(cm, annot=True, fmt='d', cmap='Blues',
            xticklabels=LABEL_COLS, yticklabels=LABEL_COLS, ax=ax5)
ax5.set_title('Confusion Matrix — Plant Disease Detection V2', fontsize=14)
ax5.set_xlabel('Predicted')
ax5.set_ylabel('True')
cm_path = os.path.join(OUTPUT_DIR, "confusion_matrix_v2.png")
plt.savefig(cm_path, dpi=150, bbox_inches='tight')
plt.close()
print(f"Confusion matrix saved to: {cm_path}")


# ============================================================
# 11. Save model
# ============================================================
print("\n" + "=" * 60)
print("Saving model...")
print("=" * 60)

model_path = os.path.join(OUTPUT_DIR, "model_tanaman_v2.keras")
model.save(model_path)
print(f"Model saved: {model_path}")

# Save labels
labels_path = os.path.join(OUTPUT_DIR, "labels.txt")
with open(labels_path, "w") as f:
    for label in LABEL_COLS:
        f.write(label + "\n")
print(f"Labels saved: {labels_path}")


# ============================================================
# 12. TFLite export
# ============================================================
print("\n" + "=" * 60)
print("Exporting TFLite models...")
print("=" * 60)

# Float32 (full precision)
try:
    converter = tf.lite.TFLiteConverter.from_keras_model(model)
    tflite_model = converter.convert()
    tflite_path = os.path.join(OUTPUT_DIR, "model_tanaman_v2_float32.tflite")
    with open(tflite_path, "wb") as f:
        f.write(tflite_model)
    print(f"TFLite float32 model saved: {tflite_path}")
    print(f"  Size: {len(tflite_model) / (1024*1024):.1f} MB")
except Exception as e:
    print(f"Error saving TFLite float32: {e}")

# Optimized (dynamic range quantization)
try:
    converter = tf.lite.TFLiteConverter.from_keras_model(model)
    converter.optimizations = [tf.lite.Optimize.DEFAULT]
    tflite_quantized = converter.convert()
    tflite_opt_path = os.path.join(OUTPUT_DIR, "model_tanaman_v2_optimized.tflite")
    with open(tflite_opt_path, "wb") as f:
        f.write(tflite_quantized)
    print(f"TFLite optimized model saved: {tflite_opt_path}")
    print(f"  Size: {len(tflite_quantized) / (1024*1024):.1f} MB")
except Exception as e:
    print(f"Error saving TFLite optimized: {e}")


# ============================================================
# Done!
# ============================================================
print("\n" + "=" * 60)
print("  SELESAI!")
print(f"  Final Validation Accuracy: {val_accuracy * 100:.2f}%")
print("=" * 60)
