import os
import sys
import numpy as np
from PIL import Image
import tensorflow as tf

def load_labels(label_path):
    with open(label_path, 'r') as f:
        return [line.strip() for line in f.readlines() if line.strip()]

def preprocess_image(image_path, input_size=(224, 224)):
    img = Image.open(image_path).convert('RGB')
    img = img.resize(input_size, Image.Resampling.LANCZOS)
    img_array = np.array(img).astype(np.float32)
    img_array = img_array / 255.0  # Normalization
    return np.expand_dims(img_array, axis=0)

def run_inference(model_path, label_path, image_path):
    # Load labels
    labels = load_labels(label_path)
    
    # Load TFLite model and allocate tensors.
    interpreter = tf.lite.Interpreter(model_path=model_path)
    interpreter.allocate_tensors()

    # Get input and output details.
    input_details = interpreter.get_input_details()
    output_details = interpreter.get_output_details()

    # Preprocess image
    input_shape = input_details[0]['shape'][1:3]
    input_data = preprocess_image(image_path, input_shape)

    # Set input tensor
    interpreter.set_tensor(input_details[0]['index'], input_data)

    # Run inference
    interpreter.invoke()

    # Get output data
    output_data = interpreter.get_tensor(output_details[0]['index'])[0]
    
    # Get top prediction
    max_idx = np.argmax(output_data)
    confidence = output_data[max_idx]
    label = labels[max_idx]

    return label, confidence

if __name__ == "__main__":
    if len(sys.argv) < 2:
        print("Usage: python inference.py <image_path>")
        sys.exit(1)

    # Paths (standard relative to project root)
    script_dir = os.path.dirname(os.path.abspath(__file__))
    project_root = os.path.abspath(os.path.join(script_dir, "../../"))
    
    model_path = os.path.join(project_root, "assets/models/food_freshness_model.tflite")
    label_path = os.path.join(project_root, "assets/models/freshness_classes.txt")
    image_path = sys.argv[1]

    if not os.path.exists(image_path):
        print(f"Error: Image not found at {image_path}")
        sys.exit(1)

    print(f"Analyzing image: {image_path}")
    print("-" * 30)
    
    try:
        label, score = run_inference(model_path, label_path, image_path)
        print(f"Prediction: {label}")
        print(f"Confidence: {score:.2%}")
        
        status = "FRESH" if "fresh" in label.lower() else "ROTTEN"
        print(f"Status: {status}")
    except Exception as e:
        print(f"An error occurred: {e}")
