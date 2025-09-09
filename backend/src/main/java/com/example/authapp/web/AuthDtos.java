package com.example.authapp.web;

import jakarta.validation.constraints.NotBlank;

public class AuthDtos {
  public static class LoginRequest {
    @NotBlank public String username;
    @NotBlank public String password;
  }
  public static class SignupRequest {
    @NotBlank public String username;
    @NotBlank public String password;
    @NotBlank public String confirmPassword;
  }
  public static class MessageResponse {
    public String message;
    public MessageResponse(String m){ this.message = m; }
  }
}

