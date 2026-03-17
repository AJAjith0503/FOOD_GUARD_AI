import os
import sys
import numpy as np
from PIL import Image
import tensorflow as tf
from inference import run_inference, load_labels

def batch_evaluate(model_path, label_path, data_dir):
    labels = load_labels(label_path)
    correct = 0
    total = 0
    
    print(f"Evaluating model on directory: {data_dir}")
    print("-" * 50)
    print(f"{'Filename':<30} | {'Predicted':<15} | {'Score'}")
    print("-" * 50)

    for filename in os.listdir(data_dir):
        if filename.lower().endswith(('.png', '.jpg', '.jpeg')):
            image_path = os.path.join(data_dir, filename)
            try:
                label, score = run_inference(model_path, label_path, image_path)
                print(f"{filename[:30]:<30} | {label:<15} | {score:.2%}")
                
                # If filename contains the label, we can calculate accuracy
                # e.g., 'fresh_apple_01.jpg' contains 'FreshApple'
                if any(cls.lower() in filename.lower() for cls in labels):
                    if label.lower() in filename.lower():
                        correct += 1
                    total += 1
            except Exception as e:
                print(f"Error processing {filename}: {e}")

    if total > 0:
        print("-" * 50)
        print(f"Accuracy (based on filenames): {correct/total:.2%}")
    else:
        print("\nEvaluation complete. No ground truth found in filenames for accuracy calculation.")

if __name__ == "__main__":
    if len(sys.argv) < 2:
        print("Usage: python batch_evaluate.py <data_directory>")
        sys.exit(1)

    script_dir = os.path.dirname(os.path.abspath(__file__))
    project_root = os.path.abspath(os.path.join(script_dir, "../../"))
    
    model_path = os.path.join(project_root, "assets/models/food_freshness_model.tflite")
    label_path = os.path.join(project_root, "assets/models/freshness_classes.txt")
    data_dir = sys.argv[1]

    if not os.path.isdir(data_dir):
        print(f"Error: Directory not found at {data_dir}")
        sys.exit(1)

    batch_evaluate(model_path, label_path, data_dir)
