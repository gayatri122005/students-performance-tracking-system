# SPTS Pro – Student Performance Tracking System

> A Flutter and Firebase-based academic performance tracking application that helps students monitor semester results, assessments, academic progress, KT risk, and personalized improvement recommendations.

---

## 📌 Project Overview

SPTS Pro (Student Performance Tracking System) is a mobile application designed to help students monitor and understand their academic performance.

The application collects academic information such as semester results, quizzes, assignments, and assessment performance and presents the information through a structured student dashboard.

The system also provides performance analysis, academic progress tracking, KT-risk identification, prediction history, notifications, and personalized academic recommendations.

---

## 🎯 Problem Statement

Students often have difficulty tracking their academic performance across multiple semesters, subjects, quizzes, and assessments.

SPTS Pro provides a centralized platform where students can:

- Track academic performance
- Monitor semester progress
- Record assessment results
- Identify weak areas
- Monitor KT risk
- Review prediction history
- Receive academic recommendations

---

## ✨ Key Features

### 🔐 User Authentication
- User registration and login
- Firebase Authentication
- Google Sign-In integration
- Authenticated user session management

### 📊 Academic Performance Tracking
- Semester-wise academic performance tracking
- Centralized student performance information
- Academic progress monitoring
- Performance history tracking

### 📝 Assessment Management
- Quiz and assignment performance tracking
- Assessment result management
- Subject-wise assessment records
- Assessment performance analysis

### 📈 Performance Analysis
- Analysis of semester results
- Identification of academic strengths
- Identification of areas requiring improvement
- Performance trend monitoring

### ⚠️ KT Risk Identification
- Identification of subjects requiring attention
- Academic risk monitoring
- KT-risk focused performance analysis
- Improvement-oriented academic planning

### 🎯 Academic Recommendations
- Personalized academic recommendations
- Recommended assessments
- Improvement suggestions based on performance
- Academic planning support

### 🔮 Prediction & History
- Academic prediction records
- Prediction history tracking
- Semester progress comparison
- Performance-based academic planning

### 🔔 Notifications
- Academic notifications
- Performance-related alerts
- Local notification support

### 📄 Reports
- Academic performance report generation
- PDF report creation
- Report printing support

### ☁️ Cloud Data Management
- Cloud Firestore database
- User-specific academic data
- Firebase-based data synchronization
- Firestore security rules for user data protection

---


## 🛠️ Technology Stack

| Technology | Purpose |
|---|---|
| **Flutter** | Cross-platform mobile application development |
| **Dart** | Primary programming language |
| **Firebase Authentication** | User registration, login and authentication |
| **Google Sign-In** | Google-based user authentication |
| **Cloud Firestore** | Cloud database for student and academic data |
| **Provider** | Application state management |
| **Flutter Local Notifications** | Local academic and application notifications |
| **Connectivity Plus** | Network connectivity monitoring |
| **Shared Preferences** | Local application preferences and lightweight data storage |
| **PDF** | Academic report generation |
| **Printing** | PDF report printing and sharing support |
| **Path Provider** | Access to application-specific file system paths |
| **Git** | Version control |
| **GitHub** | Source code hosting and project collaboration |

---

### Core Technologies

```text
Frontend
└── Flutter + Dart

Authentication
├── Firebase Authentication
└── Google Sign-In

Database
└── Cloud Firestore

State Management
└── Provider

Notifications
└── Flutter Local Notifications

Reports
├── PDF
└── Printing

Storage / Utilities
├── Shared Preferences
├── Path Provider
└── Connectivity Plus

Version Control
├── Git
└── GitHub

---

## 📦 Main Application Modules

---
| Module | Description |
|---|---|
| Authentication | Registration, login and Google Sign-In |
| Student Profile | User profile and academic information |
| Dashboard | Overview of academic performance |
| Academic Performance | Semester and subject performance tracking |
| Assessments | Quiz, assignment and assessment records |
| Performance Analysis | Strength and improvement-area analysis |
| KT Risk | Identification of academic risk areas |
| Prediction | Academic prediction and planning |
| Recommendations | Personalized improvement suggestions |
| Notifications | Academic and application notifications |
| Reports | PDF-based academic reports |

---

## 🏗️ Application Architecture

```text
                    ┌─────────────────────┐
                    │     Flutter UI      │
                    │  Screens / Widgets  │
                    └──────────┬──────────┘
                               │
                               ▼
                    ┌─────────────────────┐
                    │   State Management  │
                    │      Provider       │
                    └──────────┬──────────┘
                               │
                               ▼
                    ┌─────────────────────┐
                    │ Application Logic   │
                    │ Models / Services   │
                    └──────────┬──────────┘
                               │
                ┌──────────────┴──────────────┐
                ▼                             ▼
      ┌──────────────────┐          ┌──────────────────┐
      │ Firebase Auth    │          │ Cloud Firestore  │
      │                  │          │                  │
      │ Login / Signup   │          │ Academic Data    │
      │ Google Sign-In   │          │ Assessments      │
      └──────────────────┘          │ Predictions      │
                                    │ Notifications     │
                                    └──────────────────┘
